export interface ImCredential {
  imAccid: string
  imToken: string
}
export function isAccountValid(account: string): boolean {
  const value = account.trim()
  return value.length > 0 && !/\s/.test(value)
}
export function isPasswordValid(password: string): boolean {
  return password.length > 0
}
export function isCredentialValid(credential: ImCredential): boolean {
  return typeof credential.imAccid === 'string' && credential.imAccid.length > 0 &&
    typeof credential.imToken === 'string' && credential.imToken.length > 0
}
