enum MobileNavigationSection {
  music(
    title: 'Músicas',
    navLabel: 'Músicas',
    description: 'Faixas curtas e biblioteca musical local',
  ),
  podcasts(
    title: 'Podcasts',
    navLabel: 'Podcasts',
    description: 'Episódios longos com retomada e velocidade',
  ),
  playlists(
    title: 'Playlists',
    navLabel: 'Playlists',
    description: 'Coleções organizadas e fila de reprodução',
  ),
  downloads(
    title: 'Downloads',
    navLabel: 'Downloads',
    description: 'Fila transparente, vídeos temporários e histórico',
  ),
  // "Configurações" não cabe em um quinto da largura de um celular.
  settings(
    title: 'Configurações',
    navLabel: 'Ajustes',
    description: 'Aparência do aplicativo',
  );

  const MobileNavigationSection({
    required this.title,
    required this.navLabel,
    required this.description,
  });

  final String title;
  final String navLabel;
  final String description;
}
