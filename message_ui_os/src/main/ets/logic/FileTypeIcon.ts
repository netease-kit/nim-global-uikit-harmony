/** 文件消息图标：仅 Word、Excel、PowerPoint、PDF、TXT 使用彩色图标，其余统一使用灰色通用图标。 */
export function fileMessageIcon(name?: string, extension?: string): Resource {
  const fileName = (name ?? '').trim()
  const dot = fileName.lastIndexOf('.')
  const raw = dot >= 0 ? fileName.substring(dot + 1) : (extension ?? '')
  const ext = raw.replace(/^\./, '').trim().toLocaleLowerCase()
  if (ext === 'pdf') { return $r('app.media.os_file_pdf') }
  if (ext === 'doc' || ext === 'docx' || ext === 'docm') { return $r('app.media.os_file_word') }
  if (ext === 'xls' || ext === 'xlsx' || ext === 'xlsm') { return $r('app.media.os_file_excel') }
  if (ext === 'ppt' || ext === 'pptx' || ext === 'pptm') { return $r('app.media.os_file_ppt') }
  if (ext === 'txt') { return $r('app.media.os_file_text') }
  return $r('app.media.os_file')
}
