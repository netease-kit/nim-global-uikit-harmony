const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')

const root = path.resolve(__dirname, '../..')
const read = file => fs.readFileSync(path.join(root, file), 'utf8')

test('About page keeps UIKit version, shows SDK version from the SDK package, and adds the CommsEase website entry', () => {
  const settings = read('imkit_sample_os/src/main/ets/pages/SettingsPages.ets')
  const about = settings.slice(settings.indexOf('export struct AboutPage'), settings.indexOf('@Builder\nexport function AppearanceBuilder'))
  assert.match(settings, /import \{ IM_SDK_VERSION \} from '@nimsdk\/base'/)
  assert.match(about, /this\.version\(\$r\('app\.string\.os_uikit_version'\), '1\.0\.0'\)/)
  assert.match(about, /this\.version\(\$r\('app\.string\.os_sdk_version'\), IM_SDK_VERSION\)/)
  assert.match(about, /SettingsLink\(\{ title: \$r\('app\.string\.os_about'\), source: \$r\('app\.media\.os_info'\),\s*onPress: \(\) => this\.pathStack\.pushPath\(\{ name: RouteNames\.ABOUT_WEB \}\) \}\)/)
  assert.match(settings, /private confirmLogout\(\): void[\s\S]*?showAlertDialog/)
  assert.match(settings, /SettingsChoice\(\{ title: \$r\('app\.string\.os_light'\), group: 'appearance'[\s\S]*?SettingsChoice\(\{ title: \$r\('app\.string\.os_dark'\), group: 'appearance'/)
})

test('About website page uses the old factory ArkWeb loading pattern for the overseas site', () => {
  const page = read('imkit_sample_os/src/main/ets/pages/AboutWebPage.ets')
  const routeMap = JSON.parse(read('imkit_sample_os/src/main/resources/base/profile/route_map.json'))
  const route = routeMap.routerMap.find(item => item.name === 'OsAboutWeb')
  assert.deepEqual(route, { name: 'OsAboutWeb', pageSourceFile: 'src/main/ets/pages/AboutWebPage.ets', buildFunction: 'AboutWebBuilder' })
  assert.match(read('chat_core_os/src/main/ets/navigation/RouteNames.ets'), /static readonly ABOUT_WEB: string = 'OsAboutWeb'/)
  assert.match(page, /import \{ webview \} from '@kit\.ArkWeb'/)
  assert.match(page, /const ABOUT_URL = 'https:\/\/commsease\.com\/'/)
  assert.match(page, /Web\(\{ src: ABOUT_URL, controller: this\.webController \}\)/)
  assert.match(page, /webview\.WebviewController\.prepareForPageLoad\(ABOUT_URL, true, 2\)/)
  assert.match(page, /onRefreshAccessedHistory\(\(\) => \{ this\.isLoading = false \}\)/)
  assert.match(page, /if \(this\.isLoading\) \{\s*LoadingProgress\(\)/)
  assert.match(page, /OsDestinationHeader\(\{ title: \$r\('app\.string\.os_about'\), onBack: \(\) => this\.pathStack\.pop\(\) \}\)/)
  assert.match(page, /@Builder\nexport function AboutWebBuilder\(\) \{ AboutWebPage\(\) \}/)
})

test('About and NIM SDK version labels use the requested public copy in all three languages', () => {
  const expected = {
    base: { about: 'About CommsEase', sdk: 'NIM SDK version' },
    zh_CN: { about: '关于 CommsEase', sdk: 'NIM SDK 版本' },
    ar: { about: 'حول CommsEase', sdk: 'إصدار NIM SDK' }
  }
  for (const [language, labels] of Object.entries(expected)) {
    const strings = JSON.parse(read(`chat_core_os/src/main/resources/${language}/element/string.json`)).string
    const value = name => strings.find(item => item.name === name)?.value
    assert.equal(value('os_about'), labels.about, language)
    assert.equal(value('os_sdk_version'), labels.sdk, language)
  }
})
