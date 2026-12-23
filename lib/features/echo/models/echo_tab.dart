/// As abas da tela do Echo no Hub.
///
/// Com nome aqui, e não escritas em cada lugar, porque quem pede uma aba
/// está em outra janela: o painel do Echo diz ao Hub onde cair (ver
/// `HubDestination`), e um rótulo trocado só de um lado levaria aos ajustes
/// sem erro nenhum.
abstract final class EchoTab {
  static const settings = 'Ajustes';
  static const meetings = 'Reuniões';
}
