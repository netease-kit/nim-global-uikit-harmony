/** 仅投影分节，保留原SDK对象引用且不重排来源数组。 */
export class ForwardSectionRow<T> {
  readonly item: T
  readonly section: string
  readonly startsSection: boolean
  constructor(item: T, section: string, startsSection: boolean) {
    this.item = item; this.section = section; this.startsSection = startsSection
  }
}
function sectionFor(name: string): string {
  const first = name.trim().charAt(0).toUpperCase()
  return /^[A-Z]$/.test(first) ? first : '#'
}
export function forwardSectionRows<T>(items: T[], nameFor: (item: T) => string): ForwardSectionRow<T>[] {
  const ordered = items.slice().sort((first: T, second: T): number => {
    const a = sectionFor(nameFor(first)); const b = sectionFor(nameFor(second))
    if (a !== b) { return a === '#' ? 1 : b === '#' ? -1 : a.localeCompare(b) }
    return nameFor(first).localeCompare(nameFor(second))
  })
  let previous = ''
  return ordered.map((item: T, index: number): ForwardSectionRow<T> => {
    const section = sectionFor(nameFor(item))
    const row = new ForwardSectionRow(item, section, index === 0 || previous !== section)
    previous = section
    return row
  })
}

/** 选择器自己的标识，不复制或持有SDK实体。 */
export class ForwardTarget {
  readonly id: string
  readonly friend: boolean
  readonly key: string
  constructor(id: string, friend: boolean, key: string = id) { this.id = id; this.friend = friend; this.key = key }
}
export function toggleForwardTarget(selected: ForwardTarget[], target: ForwardTarget): ForwardTarget[] {
  const exists = selected.some((item: ForwardTarget): boolean => item.key === target.key)
  return exists ? selected.filter((item: ForwardTarget): boolean => item.key !== target.key) : selected.concat([target])
}
