/**
 * Core SVG 中无描边的单色填充图标。API 17 的 SVG colorFilter 依赖 stroke，
 * 此类图标使用 fillColor；新增或替换 SVG 时按继承后的 fill/stroke 更新本表。
 * fill=none 的描边和填描混合图标不进入本表，渐变品牌标志保留原色。
 */
export class OsIconGlyphs {
  private static readonly filled: Resource[] = [
    $r('app.media.os_contact_entry_new'),
    $r('app.media.os_contact_entry_group'),
    $r('app.media.os_contact_action_message'),
    $r('app.media.os_contact_action_video'),
    $r('app.media.os_contact_action_audio'),
    $r('app.media.os_contact_action_search'),
    $r('app.media.os_contact_content_chevron_end'),
    $r('app.media.os_contact_content_chevron_start'),
    $r('app.media.os_search_field'),
    $r('app.media.os_conversation_muted'),
    $r('app.media.os_conversation_menu_add_friend'),
    $r('app.media.os_conversation_menu_join_group'),
    $r('app.media.os_conversation_menu_discussion_group'),
    $r('app.media.os_conversation_menu_advanced_group'),
    $r('app.media.os_attachment_camera'),
    $r('app.media.os_attachment_location'),
    $r('app.media.os_attachment_video'),
    $r('app.media.os_attachment_finger_guessing'),
    $r('app.media.os_attachment_file'),
    $r('app.media.os_attachment_notification'),
    $r('app.media.os_chat_back'),
    $r('app.media.os_chat_back_rtl'),
    $r('app.media.os_chat_more'),
    $r('app.media.os_composer_add'),
    $r('app.media.os_composer_camera'),
    $r('app.media.os_composer_emoji'),
    $r('app.media.os_composer_keyboard'),
    $r('app.media.os_composer_microphone'),
    $r('app.media.os_contacts_add_header'),
    $r('app.media.os_menu_copy'),
    $r('app.media.os_menu_delete'),
    $r('app.media.os_menu_favorite'),
    $r('app.media.os_menu_forward'),
    $r('app.media.os_menu_mark'),
    $r('app.media.os_menu_more'),
    $r('app.media.os_menu_reply'),
    $r('app.media.os_menu_select'),
    $r('app.media.os_menu_unsend'),
    $r('app.media.os_tab_contacts'),
    $r('app.media.os_tab_settings'),
    $r('app.media.os_team_avatar_bolt'),
    $r('app.media.os_team_avatar_smile'),
    $r('app.media.os_team_avatar_chat'),
    $r('app.media.os_team_avatar_building'),
    $r('app.media.os_team_avatar_bulb'),
    $r('app.media.os_team_avatar_shield'),
    $r('app.media.os_team_avatar_rocket'),
    $r('app.media.os_team_avatar_gem')
  ]

  /** 方向语义图标白名单；RTL 下仅这些图标整体镜像，其余图标保持原方向。 */
  private static readonly rtlMirrored: Resource[] = [
    $r('app.media.os_chat_back'),
    $r('app.media.os_chevron_end'),
    $r('app.media.os_contact_content_chevron_end'),
    $r('app.media.os_send'),
    $r('app.media.os_forward'),
    $r('app.media.os_menu_forward'),
    $r('app.media.os_menu_reply'),
    $r('app.media.os_selection_forward'),
    $r('app.media.os_selection_merge'),
    $r('app.media.os_menu_unsend'),
    $r('app.media.os_logout')
  ]

  private static same(source: Resource, glyph: Resource): boolean {
    if (source.id >= 0 && glyph.id >= 0) { return source.id === glyph.id }
    const name = source.params?.[0] as string | undefined
    return name !== undefined && name === glyph.params?.[0]
  }

  static mirrorsInRtl(source: Resource): boolean {
    return OsIconGlyphs.rtlMirrored.some((glyph: Resource): boolean => OsIconGlyphs.same(source, glyph))
  }

  static usesFillColor(source: Resource): boolean {
    return OsIconGlyphs.filled.some((glyph: Resource): boolean => {
      if (source.id >= 0 && glyph.id >= 0) { return source.id === glyph.id }
      const name = source.params?.[0] as string | undefined
      return name !== undefined && name === glyph.params?.[0]
    })
  }
}
