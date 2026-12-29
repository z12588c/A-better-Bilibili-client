enum FollowOrderType {
  def('', '最近关注'),
  attention('attention', '最常访问'),
  earliest('', '最早关注'),
  nameAsc('', '名称 A-Z'),
  nameDesc('', '名称 Z-A'),
  mutualFirst('', '互关优先'),
  ;

  final String type;
  final String title;

  const FollowOrderType(this.type, this.title);
}
