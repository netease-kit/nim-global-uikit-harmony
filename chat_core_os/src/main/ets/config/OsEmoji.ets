/** 自有表情资源与旧协议映射，SDK评论index保持1-based原值。 */
export class OsEmoji {
  index: number
  token: string
  icon: ResourceStr
  constructor(index: number, token: string, icon: ResourceStr) {
    this.index = index
    this.token = token
    this.icon = icon
  }
}
export class OsEmojiCatalog {
  private static readonly inputItems: OsEmoji[] = [
    new OsEmoji(1, "[大笑]", $r('app.media.os_emoji_000')),
    new OsEmoji(2, "[开心]", $r('app.media.os_emoji_001')),
    new OsEmoji(3, "[色]", $r('app.media.os_emoji_002')),
    new OsEmoji(4, "[酷]", $r('app.media.os_emoji_003')),
    new OsEmoji(5, "[奸笑]", $r('app.media.os_emoji_004')),
    new OsEmoji(6, "[亲]", $r('app.media.os_emoji_005')),
    new OsEmoji(7, "[伸舌头]", $r('app.media.os_emoji_006')),
    new OsEmoji(8, "[眯眼]", $r('app.media.os_emoji_007')),
    new OsEmoji(9, "[可爱]", $r('app.media.os_emoji_008')),
    new OsEmoji(10, "[鬼脸]", $r('app.media.os_emoji_009')),
    new OsEmoji(11, "[偷笑]", $r('app.media.os_emoji_010')),
    new OsEmoji(12, "[喜悦]", $r('app.media.os_emoji_011')),
    new OsEmoji(13, "[狂喜]", $r('app.media.os_emoji_012')),
    new OsEmoji(14, "[惊讶]", $r('app.media.os_emoji_013')),
    new OsEmoji(15, "[流泪]", $r('app.media.os_emoji_014')),
    new OsEmoji(16, "[流汗]", $r('app.media.os_emoji_015')),
    new OsEmoji(17, "[天使]", $r('app.media.os_emoji_016')),
    new OsEmoji(18, "[笑哭]", $r('app.media.os_emoji_017')),
    new OsEmoji(19, "[尴尬]", $r('app.media.os_emoji_018')),
    new OsEmoji(20, "[惊恐]", $r('app.media.os_emoji_019')),
    new OsEmoji(21, "[大哭]", $r('app.media.os_emoji_020')),
    new OsEmoji(22, "[烦躁]", $r('app.media.os_emoji_021')),
    new OsEmoji(23, "[恐怖]", $r('app.media.os_emoji_022')),
    new OsEmoji(24, "[两眼冒星]", $r('app.media.os_emoji_023')),
    new OsEmoji(25, "[害羞]", $r('app.media.os_emoji_024')),
    new OsEmoji(26, "[睡着]", $r('app.media.os_emoji_025')),
    new OsEmoji(27, "[冒星]", $r('app.media.os_emoji_026')),
    new OsEmoji(28, "[口罩]", $r('app.media.os_emoji_027')),
    new OsEmoji(29, "[OK]", $r('app.media.os_emoji_028')),
    new OsEmoji(30, "[好吧]", $r('app.media.os_emoji_029')),
    new OsEmoji(31, "[鄙视]", $r('app.media.os_emoji_030')),
    new OsEmoji(32, "[难受]", $r('app.media.os_emoji_031')),
    new OsEmoji(33, "[不屑]", $r('app.media.os_emoji_032')),
    new OsEmoji(34, "[不舒服]", $r('app.media.os_emoji_033')),
    new OsEmoji(35, "[愤怒]", $r('app.media.os_emoji_034')),
    new OsEmoji(36, "[鬼怪]", $r('app.media.os_emoji_035')),
    new OsEmoji(37, "[发怒]", $r('app.media.os_emoji_036')),
    new OsEmoji(38, "[生气]", $r('app.media.os_emoji_037')),
    new OsEmoji(39, "[不高兴]", $r('app.media.os_emoji_038')),
    new OsEmoji(40, "[皱眉]", $r('app.media.os_emoji_039')),
    new OsEmoji(41, "[心碎]", $r('app.media.os_emoji_040')),
    new OsEmoji(42, "[心动]", $r('app.media.os_emoji_041')),
    new OsEmoji(43, "[好的]", $r('app.media.os_emoji_042')),
    new OsEmoji(44, "[低级]", $r('app.media.os_emoji_043')),
    new OsEmoji(45, "[赞]", $r('app.media.os_emoji_044')),
    new OsEmoji(46, "[鼓掌]", $r('app.media.os_emoji_045')),
    new OsEmoji(47, "[给力]", $r('app.media.os_emoji_046')),
    new OsEmoji(48, "[打你]", $r('app.media.os_emoji_047')),
    new OsEmoji(49, "[阿弥陀佛]", $r('app.media.os_emoji_048')),
    new OsEmoji(50, "[拜拜]", $r('app.media.os_emoji_049')),
    new OsEmoji(51, "[第一]", $r('app.media.os_emoji_050')),
    new OsEmoji(52, "[拳头]", $r('app.media.os_emoji_051')),
    new OsEmoji(53, "[手掌]", $r('app.media.os_emoji_052')),
    new OsEmoji(54, "[剪刀]", $r('app.media.os_emoji_053')),
    new OsEmoji(55, "[招手]", $r('app.media.os_emoji_054')),
    new OsEmoji(56, "[不要]", $r('app.media.os_emoji_055')),
    new OsEmoji(57, "[举着]", $r('app.media.os_emoji_056')),
    new OsEmoji(58, "[思考]", $r('app.media.os_emoji_057')),
    new OsEmoji(59, "[猪头]", $r('app.media.os_emoji_058')),
    new OsEmoji(60, "[不听]", $r('app.media.os_emoji_059')),
    new OsEmoji(61, "[不看]", $r('app.media.os_emoji_060')),
    new OsEmoji(62, "[不说]", $r('app.media.os_emoji_061')),
    new OsEmoji(63, "[猴子]", $r('app.media.os_emoji_062')),
    new OsEmoji(64, "[炸弹]", $r('app.media.os_emoji_063')),
    new OsEmoji(65, "[睡觉]", $r('app.media.os_emoji_064')),
    new OsEmoji(66, "[筋斗云]", $r('app.media.os_emoji_065')),
    new OsEmoji(67, "[火箭]", $r('app.media.os_emoji_066')),
    new OsEmoji(68, "[救护车]", $r('app.media.os_emoji_067')),
    new OsEmoji(69, "[便便]", $r('app.media.os_emoji_068'))
  ]
  private static readonly reactionItems: OsEmoji[] = [
    new OsEmoji(1, '💯', $r('app.media.os_reaction_001')),
    new OsEmoji(2, '🎯', $r('app.media.os_reaction_002')),
    new OsEmoji(3, '👌', $r('app.media.os_reaction_003')),
    new OsEmoji(4, '🤝', $r('app.media.os_reaction_004')),
    new OsEmoji(5, '🙏', $r('app.media.os_reaction_005')),
    new OsEmoji(6, '✌️', $r('app.media.os_reaction_006')),
    new OsEmoji(7, '🤙', $r('app.media.os_reaction_007')),
    new OsEmoji(8, '🤞', $r('app.media.os_reaction_008')),
    new OsEmoji(9, '💪', $r('app.media.os_reaction_009')),
    new OsEmoji(10, '👋', $r('app.media.os_reaction_010')),
    new OsEmoji(11, '✋', $r('app.media.os_reaction_011')),
    new OsEmoji(12, '🖐️', $r('app.media.os_reaction_012')),
    new OsEmoji(13, '🙌', $r('app.media.os_reaction_013')),
    new OsEmoji(14, '👐', $r('app.media.os_reaction_014')),
    new OsEmoji(15, '🫶', $r('app.media.os_reaction_015')),
    new OsEmoji(16, '🫰', $r('app.media.os_reaction_016')),
    new OsEmoji(17, '👉', $r('app.media.os_reaction_017')),
    new OsEmoji(18, '👈', $r('app.media.os_reaction_018')),
    new OsEmoji(19, '👍', $r('app.media.os_reaction_019')),
    new OsEmoji(20, '👏', $r('app.media.os_reaction_020')),
    new OsEmoji(21, '✅', $r('app.media.os_reaction_021')),
    new OsEmoji(22, '❌', $r('app.media.os_reaction_022')),
    new OsEmoji(23, '👀', $r('app.media.os_reaction_023')),
    new OsEmoji(24, '💬', $r('app.media.os_reaction_024')),
    new OsEmoji(25, '🥇', $r('app.media.os_reaction_025')),
    new OsEmoji(26, '🏆', $r('app.media.os_reaction_026')),
    new OsEmoji(27, '😍', $r('app.media.os_reaction_027')),
    new OsEmoji(28, '😘', $r('app.media.os_reaction_028')),
    new OsEmoji(29, '😎', $r('app.media.os_reaction_029')),
    new OsEmoji(30, '🤔', $r('app.media.os_reaction_030')),
    new OsEmoji(31, '😅', $r('app.media.os_reaction_031')),
    new OsEmoji(32, '😭', $r('app.media.os_reaction_032')),
    new OsEmoji(33, '😡', $r('app.media.os_reaction_033')),
    new OsEmoji(34, '🥰', $r('app.media.os_reaction_034')),
    new OsEmoji(35, '😇', $r('app.media.os_reaction_035')),
    new OsEmoji(36, '🤩', $r('app.media.os_reaction_036')),
    new OsEmoji(37, '😋', $r('app.media.os_reaction_037')),
    new OsEmoji(38, '😛', $r('app.media.os_reaction_038')),
    new OsEmoji(39, '🙄', $r('app.media.os_reaction_039')),
    new OsEmoji(40, '😱', $r('app.media.os_reaction_040')),
    new OsEmoji(41, '😴', $r('app.media.os_reaction_041')),
    new OsEmoji(42, '🤗', $r('app.media.os_reaction_042')),
    new OsEmoji(43, '😏', $r('app.media.os_reaction_043')),
    new OsEmoji(44, '😢', $r('app.media.os_reaction_044')),
    new OsEmoji(45, '😤', $r('app.media.os_reaction_045')),
    new OsEmoji(46, '🤯', $r('app.media.os_reaction_046')),
    new OsEmoji(47, '🥴', $r('app.media.os_reaction_047')),
    new OsEmoji(48, '🥳', $r('app.media.os_reaction_048')),
    new OsEmoji(49, '😬', $r('app.media.os_reaction_049')),
    new OsEmoji(50, '🤓', $r('app.media.os_reaction_050')),
    new OsEmoji(51, '😈', $r('app.media.os_reaction_051')),
    new OsEmoji(52, '💀', $r('app.media.os_reaction_052')),
    new OsEmoji(53, '🤡', $r('app.media.os_reaction_053')),
    new OsEmoji(54, '👻', $r('app.media.os_reaction_054')),
    new OsEmoji(55, '🤖', $r('app.media.os_reaction_055')),
    new OsEmoji(56, '😺', $r('app.media.os_reaction_056')),
    new OsEmoji(57, '😸', $r('app.media.os_reaction_057')),
    new OsEmoji(58, '😹', $r('app.media.os_reaction_058')),
    new OsEmoji(59, '😻', $r('app.media.os_reaction_059')),
    new OsEmoji(60, '😼', $r('app.media.os_reaction_060')),
    new OsEmoji(61, '😽', $r('app.media.os_reaction_061')),
    new OsEmoji(62, '🙀', $r('app.media.os_reaction_062')),
    new OsEmoji(63, '😿', $r('app.media.os_reaction_063')),
    new OsEmoji(64, '😾', $r('app.media.os_reaction_064')),
    new OsEmoji(65, '❤️', $r('app.media.os_reaction_065')),
    new OsEmoji(66, '🧡', $r('app.media.os_reaction_066')),
    new OsEmoji(67, '💛', $r('app.media.os_reaction_067')),
    new OsEmoji(68, '💚', $r('app.media.os_reaction_068')),
    new OsEmoji(69, '💙', $r('app.media.os_reaction_069')),
    new OsEmoji(70, '💜', $r('app.media.os_reaction_070')),
    new OsEmoji(71, '🖤', $r('app.media.os_reaction_071')),
    new OsEmoji(72, '🤍', $r('app.media.os_reaction_072')),
    new OsEmoji(73, '💔', $r('app.media.os_reaction_073')),
    new OsEmoji(74, '💖', $r('app.media.os_reaction_074')),
    new OsEmoji(75, '💗', $r('app.media.os_reaction_075')),
    new OsEmoji(76, '💓', $r('app.media.os_reaction_076')),
    new OsEmoji(77, '💞', $r('app.media.os_reaction_077')),
    new OsEmoji(78, '💕', $r('app.media.os_reaction_078')),
    new OsEmoji(79, '❣️', $r('app.media.os_reaction_079')),
    new OsEmoji(80, '💘', $r('app.media.os_reaction_080')),
    new OsEmoji(81, '💝', $r('app.media.os_reaction_081')),
    new OsEmoji(82, '💟', $r('app.media.os_reaction_082')),
    new OsEmoji(83, '🐶', $r('app.media.os_reaction_083')),
    new OsEmoji(84, '🐱', $r('app.media.os_reaction_084')),
    new OsEmoji(85, '🐭', $r('app.media.os_reaction_085')),
    new OsEmoji(86, '🐹', $r('app.media.os_reaction_086')),
    new OsEmoji(87, '🐰', $r('app.media.os_reaction_087')),
    new OsEmoji(88, '🦊', $r('app.media.os_reaction_088')),
    new OsEmoji(89, '🐻', $r('app.media.os_reaction_089')),
    new OsEmoji(90, '🐼', $r('app.media.os_reaction_090')),
    new OsEmoji(91, '🐨', $r('app.media.os_reaction_091')),
    new OsEmoji(92, '🐯', $r('app.media.os_reaction_092')),
    new OsEmoji(93, '🦁', $r('app.media.os_reaction_093')),
    new OsEmoji(94, '🐮', $r('app.media.os_reaction_094')),
    new OsEmoji(95, '🐷', $r('app.media.os_reaction_095')),
    new OsEmoji(96, '🐸', $r('app.media.os_reaction_096')),
    new OsEmoji(97, '🐵', $r('app.media.os_reaction_097')),
    new OsEmoji(98, '🐔', $r('app.media.os_reaction_098')),
    new OsEmoji(99, '🐧', $r('app.media.os_reaction_099')),
    new OsEmoji(100, '🐦', $r('app.media.os_reaction_100')),
    new OsEmoji(101, '🦄', $r('app.media.os_reaction_101')),
    new OsEmoji(102, '🐝', $r('app.media.os_reaction_102')),
    new OsEmoji(103, '🐙', $r('app.media.os_reaction_103')),
    new OsEmoji(104, '🦀', $r('app.media.os_reaction_104')),
    new OsEmoji(105, '🌞', $r('app.media.os_reaction_105')),
    new OsEmoji(106, '⭐', $r('app.media.os_reaction_106')),
    new OsEmoji(107, '🌟', $r('app.media.os_reaction_107')),
    new OsEmoji(108, '✨', $r('app.media.os_reaction_108')),
    new OsEmoji(109, '⚡', $r('app.media.os_reaction_109')),
    new OsEmoji(110, '🔥', $r('app.media.os_reaction_110')),
    new OsEmoji(111, '🌈', $r('app.media.os_reaction_111')),
    new OsEmoji(112, '🌸', $r('app.media.os_reaction_112'))
  ]
  /** 输入菜单与快捷评论共用同一套资源，按 SDK 原始目录 1..112 从 💯 开始。 */
  static input(): OsEmoji[] { return OsEmojiCatalog.reactionItems.slice() }
  /** 与旧 nimkit 默认 provider 一致：SDK 原始目录按 1..112 顺序展示。 */
  static all(): OsEmoji[] { return OsEmojiCatalog.reactionItems.slice() }
  /** 解析与渲染兼容两套资源：旧协议 token 仍映射旧图，新输入 token 映射评论图。 */
  static compat(): OsEmoji[] { return OsEmojiCatalog.inputItems.concat(OsEmojiCatalog.reactionItems) }
  static tokens(): string[] { return OsEmojiCatalog.compat().map((emoji: OsEmoji): string => emoji.token) }
  static quick(): OsEmoji[] {
    // 来源：旧 MessageReactionUtils.QUICK_REACTION_INDEXES，
    // MessageReactionManager.getQuickReactionIndexes(true) 为加号入口保留第 7 格，仅取前 6 项。
    // 已逐图核对：3=👌、5=🙏、1=💯、21=✅、65=❤️、19=👍；输入 token 目录独立。
    const indexes: number[] = [3, 5, 1, 21, 65, 19]
    const items: OsEmoji[] = []
    indexes.forEach((index: number) => {
      const emoji = OsEmojiCatalog.byIndex(index)
      if (emoji) { items.push(emoji) }
    })
    return items
  }
  static byIndex(index: number): OsEmoji | undefined {
    return OsEmojiCatalog.reactionItems.find((item: OsEmoji) => item.index === index)
  }
  static fromToken(token: string): OsEmoji | undefined {
    return OsEmojiCatalog.reactionItems.find((item: OsEmoji) => item.token === token) ??
      OsEmojiCatalog.inputItems.find((item: OsEmoji) => item.token === token)
  }
}
