// Keep each lazy row's section boundary with its original SDK object across reloads.
export class ContactSectionRow<T> {
  readonly item: T
  readonly section: string
  readonly startsSection: boolean
  constructor(item: T, section: string, startsSection: boolean) {
    this.item = item
    this.section = section
    this.startsSection = startsSection
  }
}

export function contactSectionRows<T>(items: T[], sectionFor: (item: T) => string): ContactSectionRow<T>[] {
  let previous = ''
  return items.map((item: T, index: number) => {
    const section = sectionFor(item)
    const row = new ContactSectionRow(item, section, index === 0 || previous !== section)
    previous = section
    return row
  })
}
