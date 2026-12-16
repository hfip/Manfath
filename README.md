<div align="center">

<img src="docs/icon.svg" width="128" height="128" alt="Manfath icon">

# Manfath

A local on-device packet tunnel for iOS that lets apps reach the iPhone's own services at 10.7.0.1 — no external server, and no internet traffic through the tunnel.

**نفق محلي داخل الآيفون — للوصول إلى خدمات الجهاز نفسه عبر `10.7.0.1`.**

[![Build Manfath](https://github.com/hfip/Manfath/actions/workflows/build.yml/badge.svg)](https://github.com/hfip/Manfath/actions/workflows/build.yml)
![iOS 16+](https://img.shields.io/badge/iOS-16%2B-blue)
![Swift](https://img.shields.io/badge/Swift-5-orange)
[![License: PolyForm Noncommercial 1.0.0](https://img.shields.io/badge/License-PolyForm%20Noncommercial%201.0.0-green)](LICENSE)

[English](#english) · [العربية](#العربية)

</div>

---

## English

### Overview

Manfath (Arabic: «منفذ», meaning "port / outlet") is a standalone iOS app that opens a **local packet tunnel inside the device itself**, in the spirit of LocalDevVPN. Apps can then reach the iPhone's own services at the virtual address `10.7.0.1`, as if connecting to another machine on the network. It is address-compatible with tools that expect a LocalDevVPN-style tunnel at `10.7.0.1`; it is an independent implementation and is not affiliated with LocalDevVPN.

Manfath is **not** a general-purpose VPN: there is no external server, internet traffic does not pass through the tunnel, and your public IP address does not change.

### Features

- One-tap local tunnel start/stop with clear status and connection duration.
- Compatible device address `10.7.0.1`, shown in the app with a copy button.
- Built-in reachability test: verifies the `utun` interface exists and that a UDP packet really returns through the tunnel.
- In-app log for troubleshooting.
- English and Arabic interface, following the system language (LTR/RTL automatically).

### How it works

Only the single address `10.7.0.1/32` is routed into the tunnel; everything else bypasses it. The packet tunnel extension swaps the source and destination addresses of IPv4 packets and writes them back, so a connection to `10.7.0.1` is delivered to the device's own services.

```text
App on the iPhone
      │  connects to 10.7.0.1
      ▼
utun interface 10.7.1.1 ──► Manfath tunnel extension
      ▲                            │ swaps source/destination
      └────────────────────────────┘
      delivered to the iPhone's own services
Internet traffic ─────────────────► leaves directly, outside the tunnel
```

### Requirements

- iPhone running **iOS 16.0 or later**.
- A **paid signing certificate that supports VPN / Network Extension** (`packet-tunnel-provider`), used to sign the IPA (see [Signing](#signing)).
- Developer tools you use with the tunnel may additionally require device pairing, a Wi-Fi connection, and Developer Mode.

### Build

Building needs macOS with Xcode, plus XcodeGen and ldid:

```bash
brew install xcodegen ldid
bash scripts/build_ipa.sh
```

This produces `build/Manfath.ipa`. The app is built unsigned, then fake-signed with `ldid` (extension first, then the app) so the IPA carries the `packet-tunnel-provider` entitlement for re-signing. The same script runs on GitHub Actions via `.github/workflows/build.yml` and uploads an artifact named `Manfath-iOS`.

Project layout:

- `App/` — SwiftUI app, tunnel manager (`NETunnelProviderManager`), reachability test, English/Arabic localizations.
- `Tunnel/` — `PacketTunnelProvider` extension (`NEPacketTunnelProvider`).
- `project.yml` — XcodeGen definition (app target + embedded extension target).
- Bundle IDs: app `com.manfath.app`, extension `com.manfath.app.tunnel`.

### Signing

The tunnel only works if **all** of the following hold when you sign the IPA with your paid certificate:

1. The certificate and provisioning profile genuinely support **VPN / Network Extension**.
2. Your signing tool signs **both** the app and the extension (`Manfath.app` and `PlugIns/ManfathTunnel.appex`), not the app alone.
3. The entitlement `com.apple.developer.networking.networkextension = [packet-tunnel-provider]` remains present in both after signing.
4. The extension bundle ID stays a direct child of the app bundle ID (for example `com.manfath.app` and `com.manfath.app.tunnel`); if your tool changes the app bundle ID, it must change the extension's the same way.

If the app installs but the tunnel will not start, one of these four is almost always the cause.

### Usage & verification

1. Sign and install the IPA, open **Manfath**, tap **Start tunnel**, and approve adding the VPN configuration when iOS asks.
2. The status should become **Connected**, the duration counter should start, and the VPN icon should appear in the status bar.
3. Tap **Test now**:
   - **Tunnel interface (utun) passed** — a virtual interface with a `10.7.x` address exists (expected `10.7.1.1`). Failure means the extension did not really start (usually signing/entitlement).
   - **UDP packet returns passed** — a packet sent to `10.7.0.1` came back through the tunnel intact, so packet forwarding works. Failure with the first check passing means the interface exists but packets are not returning.
4. Use the tool you actually need (the one expecting `10.7.0.1`) while the tunnel is on.
5. Stop the tunnel from the same button and confirm the status returns to **Disconnected**. Internet access works normally in both states, because it never enters the tunnel.

### Privacy

Everything stays on the device. There is no server, no account, no analytics, and no tracking. The tunnel only carries packets addressed to `10.7.0.1`; all other traffic leaves the device directly, untouched.

### Limitations

- Does not change your public IP address and does not bypass ISP blocking or throttling — there is no external endpoint.
- The tunnel alone does not grant developer-service access: pairing, Wi-Fi, and Developer Mode requirements of your tools still apply.
- IPv4 local tunnel only, by design.

### License

Manfath is licensed under the [PolyForm Noncommercial License 1.0.0](LICENSE). In plain terms: you are free to use, modify, and share it for personal, educational, and other noncommercial purposes, as long as the license terms and the required copyright notice stay with it. Selling it or using it for commercial or monetary purposes requires separate permission from the project owner. Note that this is a source-available noncommercial license, not an OSI-approved open-source license.

---

## العربية

<div dir="rtl">

### نظرة عامة

**Manfath** (منفذ) تطبيق iOS مستقل يفتح **نفقاً محلياً داخل الجهاز نفسه**، على غرار LocalDevVPN، حتى تصل التطبيقات إلى خدمات الآيفون نفسه عبر العنوان الافتراضي `10.7.0.1` كما لو كانت تتصل بجهاز آخر على الشبكة. وهو متوافق من حيث العنوان مع الأدوات التي تتوقع نفقاً بأسلوب LocalDevVPN عند `10.7.0.1`، لكنه تنفيذ مستقل ولا ينتمي إلى LocalDevVPN.

تطبيق Manfath **ليس** VPN عاماً: لا يوجد سيرفر خارجي، وحركة الإنترنت لا تمر عبر النفق، وعنوان IP العام لا يتغير.

### المزايا

- تشغيل وإيقاف النفق المحلي بضغطة واحدة، مع حالة واضحة ومدة الاتصال.
- عنوان جهاز متوافق `10.7.0.1` يظهر داخل التطبيق مع زر نسخ.
- اختبار وصول مدمج: يتحقق من وجود واجهة `utun` ومن رجوع حزمة UDP عبر النفق فعلياً.
- سجل داخل التطبيق لتشخيص المشاكل.
- واجهة بالإنجليزية والعربية تتبع لغة النظام، مع اتجاه LTR/RTL تلقائياً.

### كيف يعمل

يُوجَّه العنوان `10.7.0.1/32` فقط داخل النفق، وبقية الحركة تتجاوزه. إضافة النفق تبدّل عنواني المصدر والوجهة في حزم IPv4 وتعيدها، فيصل الاتصال الموجه إلى `10.7.0.1` إلى خدمات الجهاز نفسه.

</div>

```text
App on the iPhone
      │  connects to 10.7.0.1
      ▼
utun interface 10.7.1.1 ──► Manfath tunnel extension
      ▲                            │ swaps source/destination
      └────────────────────────────┘
      delivered to the iPhone's own services
Internet traffic ─────────────────► leaves directly, outside the tunnel
```

<div dir="rtl">

### المتطلبات

- آيفون بنظام **iOS 16.0 أو أحدث**.
- **شهادة توقيع مدفوعة تدعم VPN / Network Extension** ‏(`packet-tunnel-provider`) لتوقيع الـ IPA (انظر [التوقيع](#التوقيع)).
- أدوات المطور التي تستخدمها مع النفق قد تحتاج أيضاً إلى اقتران بالجهاز واتصال Wi-Fi وتفعيل Developer Mode.

### البناء

يحتاج البناء إلى macOS مع Xcode، إضافة إلى XcodeGen وldid:

</div>

```bash
brew install xcodegen ldid
bash scripts/build_ipa.sh
```

<div dir="rtl">

ينتج `build/Manfath.ipa` مبنياً دون توقيع رسمي، ثم موقّعاً توقيعاً شكلياً (fake-sign) بـ `ldid` على الإضافة أولاً ثم التطبيق، حتى تحمل الحزمة صلاحية `packet-tunnel-provider` عند إعادة التوقيع. يعمل نفس السكربت على GitHub Actions عبر `.github/workflows/build.yml` ويرفع Artifact باسم `Manfath-iOS`.

بنية المشروع:

- `App/` — تطبيق SwiftUI ومدير النفق (`NETunnelProviderManager`) واختبار الوصول وترجمتا الإنجليزية والعربية.
- `Tunnel/` — إضافة `PacketTunnelProvider` ‏(`NEPacketTunnelProvider`).
- `project.yml` — تعريف المشروع لـ XcodeGen (هدف التطبيق وهدف الإضافة المضمّنة).
- Bundle ID التطبيق: `com.manfath.app` — الإضافة: `com.manfath.app.tunnel`.

### التوقيع

النفق لن يعمل إلا إذا تحقق كل ما يلي عند توقيع الـ IPA بشهادتك المدفوعة:

1. الشهادة والبروفايل يدعمان **VPN / Network Extension** فعلاً.
2. أداة التوقيع توقّع **التطبيق والإضافة معاً** (`Manfath.app` و`PlugIns/ManfathTunnel.appex`)، لا التطبيق وحده.
3. صلاحية `com.apple.developer.networking.networkextension = [packet-tunnel-provider]` باقية في الاثنين بعد التوقيع.
4. Bundle ID الإضافة يبقى ابناً مباشراً لBundle ID التطبيق (مثل `com.manfath.app` و`com.manfath.app.tunnel`)؛ إن غيّرت أداة التوقيع Bundle التطبيق فيجب أن تغيّر الإضافة بنفس النمط.

إذا تثبّت التطبيق لكن النفق لا يبدأ، فالسبب غالباً واحد من هذه الأربعة.

### الاستخدام والتحقق

1. وقّع الـ IPA وثبّته، ثم افتح **Manfath** واضغط **تشغيل النفق** ووافق على إضافة إعداد VPN عند طلب النظام.
2. الحالة يجب أن تصبح **متصل** مع بدء عدّاد مدة الاتصال، وتظهر أيقونة VPN في شريط الحالة.
3. اضغط **اختبر الآن**:
   - **واجهة النفق (utun) ناجح**: توجد واجهة افتراضية بعنوان `10.7.x` (المتوقع `10.7.1.1`). فشله يعني أن الإضافة لم تبدأ فعلياً (توقيع/صلاحية غالباً).
   - **رجوع حزمة UDP ناجح**: حزمة أُرسلت إلى `10.7.0.1` رجعت عبر النفق سليمة، أي أن تمرير الحزم يعمل. فشله مع نجاح الأول يعني أن الواجهة موجودة لكن الحزم لا تعود.
4. جرّب الأداة التي تحتاجها فعلياً (التي تتوقع `10.7.0.1`) والنفق مشغّل.
5. أوقف النفق من الزر نفسه وتأكد أن الحالة تعود إلى **منقطع**. الإنترنت يعمل طبيعياً في الحالتين، لأنه لا يدخل النفق أصلاً.

### الخصوصية

كل شيء يبقى داخل الجهاز: لا سيرفر، ولا حساب، ولا تحليلات، ولا تتبع. النفق يحمل فقط الحزم الموجهة إلى `10.7.0.1`، وبقية الحركة تخرج من الجهاز مباشرة دون مساس.

### الحدود

- لا يغيّر عنوان IP العام ولا يتجاوز حجب شركة الإنترنت أو خنقها؛ لأنه لا توجد نقطة خارجية.
- النفق وحده لا يمنح الوصول لخدمات المطور: متطلبات الاقتران وWi-Fi وDeveloper Mode الخاصة بأدواتك ما زالت قائمة.
- نفق محلي IPv4 فقط، بالتصميم.

### الرخصة

Manfath مرخّص بموجب [PolyForm Noncommercial License 1.0.0](LICENSE). باختصار: حر للاستخدام الشخصي والتعليمي وغير الربحي، وللتعديل والمشاركة، مع بقاء شروط الرخصة وإشعار الحقوق المطلوب. وممنوع بيعه أو استخدامه تجارياً أو مادياً دون إذن منفصل من صاحب المشروع. تنبيه: هذه رخصة غير تجارية للمصدر المتاح، وليست رخصة مفتوحة المصدر بالمعنى المعتمد من OSI.

</div>
