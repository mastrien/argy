/// Link enviado que não virou job, com o motivo a mostrar na tela.
final class LinkSubmissionFailure {
  const LinkSubmissionFailure({required this.url, required this.reason});

  final String url;
  final String reason;
}
