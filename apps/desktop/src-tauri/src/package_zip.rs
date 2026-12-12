//! Leitura do `.zip`: só entradas sem compressão, com tamanho conferido, e o
//! conteúdo gravado apenas em caminhos escolhidos pelo app.

use std::fs::File;
use std::io::{Read, Write};
use std::path::Path;

use zip::{CompressionMethod, ZipArchive};

use crate::error::{ArgyError, ArgyResult};
use crate::package_manifest::{
    parse_package_manifest, PackageManifest, MAX_ENTRY_BYTES, MAX_MANIFEST_BYTES, MAX_TOTAL_BYTES,
    PACKAGE_MANIFEST_ENTRY,
};

/// Injetáveis para os testes exercitarem os limites sem gigabytes.
#[derive(Debug, Clone, Copy)]
pub struct PackageLimits {
    pub max_entry_bytes: u64,
    pub max_total_bytes: u64,
    pub max_manifest_bytes: u64,
}

impl Default for PackageLimits {
    fn default() -> Self {
        Self {
            max_entry_bytes: MAX_ENTRY_BYTES,
            max_total_bytes: MAX_TOTAL_BYTES,
            max_manifest_bytes: MAX_MANIFEST_BYTES,
        }
    }
}

pub struct OpenPackage {
    archive: ZipArchive<File>,
    pub manifest: PackageManifest,
}

fn invalid(message: impl Into<String>) -> ArgyError {
    ArgyError::InvalidInput(message.into())
}

fn corrupted() -> ArgyError {
    invalid("Não foi possível ler o arquivo: ele não é um .zip válido ou está corrompido.")
}

/// Tamanho de uma entrada regular e sem compressão, como o Argy grava.
fn stored_size(archive: &mut ZipArchive<File>, name: &str) -> ArgyResult<u64> {
    let entry = archive
        .by_name(name)
        .map_err(|_| invalid(format!("O pacote não tem o arquivo {name}.")))?;
    if !entry.is_file() || entry.is_symlink() {
        return Err(invalid(format!("{name} não é um arquivo.")));
    }
    // Comprimido, um zip "bomba" encheria o disco a partir de poucos bytes.
    if entry.compression() != CompressionMethod::Stored {
        return Err(invalid(
            "O pacote não foi gerado pelo Argy: os arquivos estão comprimidos.",
        ));
    }
    Ok(entry.size())
}

fn read_manifest(archive: &mut ZipArchive<File>, max_bytes: u64) -> ArgyResult<PackageManifest> {
    let size = stored_size(archive, PACKAGE_MANIFEST_ENTRY).map_err(|_| {
        invalid("O arquivo não é um pacote do Argy: falta o manifest.json sem compressão.")
    })?;
    if size > max_bytes {
        return Err(invalid("O manifesto é grande demais."));
    }
    let entry = archive
        .by_name(PACKAGE_MANIFEST_ENTRY)
        .map_err(|_| corrupted())?;
    let mut json = Vec::new();
    entry
        .take(max_bytes)
        .read_to_end(&mut json)
        .map_err(|_| corrupted())?;
    parse_package_manifest(&json)
}

/// Abre e valida o pacote inteiro, sem gravar nada.
pub fn open_package(path: &Path) -> ArgyResult<OpenPackage> {
    open_package_with_limits(path, PackageLimits::default())
}

pub fn open_package_with_limits(path: &Path, limits: PackageLimits) -> ArgyResult<OpenPackage> {
    let mut archive = ZipArchive::new(File::open(path)?).map_err(|_| corrupted())?;
    // A biblioteca ficaria em silêncio com a última entrada repetida.
    if archive.has_duplicate_names() {
        return Err(invalid("O zip repete o mesmo arquivo."));
    }
    let manifest = read_manifest(&mut archive, limits.max_manifest_bytes)?;
    let mut total: u64 = 0;
    for track in &manifest.tracks {
        for name in std::iter::once(&track.audio_entry).chain(track.cover_entry.as_ref()) {
            let size = stored_size(&mut archive, name)?;
            total = total.saturating_add(size);
            if size == 0 || size > limits.max_entry_bytes || total > limits.max_total_bytes {
                return Err(invalid(format!(
                    "O arquivo {name} está vazio ou o pacote é grande demais."
                )));
            }
        }
    }
    Ok(OpenPackage { archive, manifest })
}

impl OpenPackage {
    pub fn size_of(&mut self, name: &str) -> ArgyResult<u64> {
        stored_size(&mut self.archive, name)
    }

    /// Grava uma entrada em `destination`; o parcial é apagado em falha.
    pub fn extract_to(&mut self, name: &str, destination: &Path) -> ArgyResult<()> {
        let result = self.copy_entry(name, destination);
        if result.is_err() {
            let _ = std::fs::remove_file(destination);
        }
        result
    }

    fn copy_entry(&mut self, name: &str, destination: &Path) -> ArgyResult<()> {
        let size = stored_size(&mut self.archive, name)?;
        let entry = self.archive.by_name(name).map_err(|_| corrupted())?;
        let mut output = File::create(destination)?;
        // A leitura até o fim também confere o CRC da entrada.
        let copied = std::io::copy(&mut entry.take(size.saturating_add(1)), &mut output)
            .map_err(|_| invalid(format!("O arquivo {name} está corrompido.")))?;
        output.flush()?;
        if copied != size {
            return Err(invalid(format!("O arquivo {name} está incompleto.")));
        }
        Ok(())
    }
}
