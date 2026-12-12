/// O lado que mudou desde a base vence; se os dois mudaram (ou não há base),
/// vale o computador, a menos que [conflict] decida outra coisa.
T mergeThreeWay<T>(T? base, T phone, T pc, {T Function()? conflict}) {
  if (phone == pc) return pc;
  if (base != null) {
    if (phone == base) return pc;
    if (pc == base) return phone;
  }
  return conflict == null ? pc : conflict();
}
