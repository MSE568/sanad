# الدليل الموحد الشامل لنظام التصميم البصري، وتدفق الشاشات الـ 47 (`37 شاشة Figma + 10 شاشات تكميلية`)، ومصفوفة التتبع الهندسية (`SANAD Master 01: UI/UX Design System, Complete 47-Screen Flow, Usability & Traceability v2.5.0-Audited`)

**نطاق الملف المدمج (100% بدون أي اختصار):** يجمع هذا الملف المرجعي الواحد كلاً من: **(1) نظام التصميم والألوان والخطوط وشرح شاشات Figma الـ 37** + **(2) مواصفات الشاشات التكميلية العشر (`38..47`) وآلة حالة `CallKit` واستبيان `SUS`** + **(3) توحيد البيانات المصرية، النوافذ الفرعية، النصوص القانونية، مصفوفة التتبع الكاملة للـ 47 شاشة، والحالات الحدية الـ 12**.

# الجزء 1 (نظام التصميم وتدفق الـ 37 شاشة الأساسية): SANAD (سَنَد) — UI/UX Design System, Visual Styles, Colors, Typography & Complete 37-Screen App Flow

**Application Name:** سَنَد — معك في كل خطوة (`SANAD HEALTHCARE`)

**Product Category:** Smart Healthcare Assistant, Medication Management & Emergency Response Platform for Elderly People

**Figma Source File:** [SANAD 37-Screen Figma Design File](https://www.google.com/search?q=https://www.figma.com/design/YlPgmc1U2Y9aesGQ489AMn/6-screen%3Fnode-id%3D0-1%26t%3DNtEJx8IsZTkS0qvk-1)

**Target Roles:** Elderly Patient (`مريض أو كبير سن`), Family / Caregiver (`فرد من العائلة أو مرافق`), and Doctor (`طبيب أو ممارس صحي` / `سَنَد الطبيب`)

**Layout Direction:** Right-to-Left (`RTL`) Arabic-First Interface with Bidirectional (`Bidi`) Support for Clinical IDs, Vital Units, and Timestamps

## 1. Brand Identity & Design Philosophy

SANAD (`سَنَد`) is designed specifically for older adults (`كبار السن`), chronic-condition patients, their family caregivers, and supervising physicians. Every visual decision balances **clinical credibility** with **familial warmth and cognitive simplicity**:

* **Geriatric-First Accessibility (`سهولة وصول فائقة`):** Oversized touch targets (`48px–56px` minimum height), high-contrast text pairings exceeding WCAG AAA standards, generous card padding, zero visual clutter, and built-in accessibility controls for large comfortable text (`حجم الخط: كبير ومريح`) and high-volume spoken prompts (`إعدادات الصوت: مستوى مرتفع`).

* **Emotional Reassurance & Trust (`طمأنينة وأمان`):** Deep trustworthy navy blues (`#00254E`, `#123B6D`) anchor primary actions and headers, paired with warm gold/amber highlights (`#F0BF56`, `#FFDEA1`) that evoke care, family connection, and helpful guidance rather than sterile hospital anxiety.

* **Voice-First & One-Tap Emergency Access:** An Egyptian/MSA Arabic voice assistant (`اتكلم مع سند — مساعدك الصوتي`) and a persistent central `SOS` bottom-navigation button ensure that users with limited vision or motor tremors can log doses, record vitals, scan prescriptions, or trigger tiered emergency calls in a single tap or spoken phrase.

* **Color-Coded Clinical Status Bars:** Cards across the patient and doctor portals use a signature vertical accent bar on the leading right edge (`4px–6px` wide) to communicate status at a glance—Warm Gold (`#F0BF56`) for pending/attention required, Medical Blue (`#2060A3`) for active/scheduled items, Neutral Grey (`#C3C6D0`) for completed items, and Crimson Red (`#BA1A1A`) for urgent alerts.

## 2. Color Palette & Semantic Design Tokens

All color values below are extracted directly from the 37 Figma artboards (`6 screen.pdf`).

### 2.1 Primary & Brand Colors (Navy & Medical Blue)

| Token Name | Hex Code | RGB Value | Visual Role & Component Usage | 
| ----- | ----- | ----- | ----- | 
| `primary-brand-navy` | `#00254E` | `rgb(0, 37, 78)` | Primary CTA buttons (`إنشاء الحساب`, `تسجيل الدخول`, `تم تناول الدواء`), active gender/meal chips, central `SOS` nav button outer ring, QR scanner backdrop, outgoing chat bubbles | 
| `primary-navy-dark` | `#001C39` | `rgb(0, 28, 57)` | Pressed states on primary navy buttons, deep gradient stop on voice assistant hero card, dark header text | 
| `primary-navy-deepest` | `#001B3C` | `rgb(0, 27, 60)` | High-emphasis heading text and top-level brand titles (`سَنَد`) | 
| `secondary-deep-navy` | `#123B6D` | `rgb(18, 59, 109)` | Secondary action buttons (`تعديل بيانات وجرعات الدواء`), gradient start on hero cards (`فريق سَنَد في خدمتك`), active tab pills | 
| `interactive-medical-blue` | `#2060A3` | `rgb(32, 96, 163)` | Links (`نسيت كلمة المرور؟`, `تغيير الوسيلة؟`), active toggle switches, verified badges, chart trend line, active bottom-nav icon, secondary card borders | 
| `deep-medical-blue` | `#004883` | `rgb(0, 72, 131)` | Supporting clinical badges, doctor specialty subtitles, secondary action icons | 
| `soft-blue-container` | `#D4E3FF` | `rgb(212, 227, 255)` | Icon containers, soft blue info banners, active filter badges, pill tags (`طبيب معتمد`, `مستقر`), quick-action button fills | 
| `light-blue-accent` | `#A8C8FF` | `rgb(168, 200, 255)` | Active speakerphone tile in Level 2 Doctor Call (`مكبر الصوت مفعل`), soft progress bar track fill, avatar outer halo ring | 
| `sky-blue-highlight` | `#80B6FE` | `rgb(128, 182, 254)` | Decorative subtle highlights on dark navy hero cards and chart range fills | 

### 2.2 Secondary Warm Gold & Amber Accents (SANAD Care Identity)

| Token Name | Hex Code | RGB Value | Visual Role & Component Usage | 
| ----- | ----- | ----- | ----- | 
| `sanad-warm-gold` | `#F0BF56` | `rgb(240, 191, 86)` | Microphone CTA button on Voice Assistant card, active onboarding pagination pill, leading right-side card status bar for pending doses & clinical alerts, logo heart accent | 
| `gold-accent-medium` | `#D4A63F` | `rgb(212, 166, 63)` | Progress bar active fill (`الخطوة ١ من ٢`), secondary gold icons, star/sparkle accents | 
| `gold-border-muted` | `#CB9E38` | `rgb(203, 158, 56)` | Subtle borders on warm reassurance banners and gold badge outlines | 
| `soft-amber-badge` | `#FFDEA1` | `rgb(255, 222, 161)` | Warm status chips (`في انتظار التأكيد`, `الجرعة القادمة الآن`, `يحتاج متابعة دورية`, `علاج مزمن`), circular icon backgrounds in reassurance banners | 
| `warm-cream-surface` | `#FFF4DC` | `rgb(255, 244, 220)` | Reassurance & tip card backgrounds (`نصيحة سند`, `متابعة عائلية نشطة`, `تنبيه المراجعة والتدقيق`, `خصوصية عائلية مصونة`) | 
| `on-amber-dark` | `#5C4300` | `rgb(92, 67, 0)` | Primary text and icons inside `#FFDEA1` and `#FFF4DC` amber/cream containers | 
| `on-amber-deep` | `#322300` | `rgb(50, 35, 0)` | High-contrast titles inside gold/amber warning and reassurance banners | 
| `on-amber-ink` | `#261900` | `rgb(38, 25, 0)` | Bold emphasis text inside warm family/security notice cards | 

### 2.3 Semantic Status & Emergency Colors (SOS, Clinical Alerts & Vitals)

| Token Name | Hex Code | RGB Value | Visual Role & Component Usage | 
| ----- | ----- | ----- | ----- | 
| `emergency-crimson` | `#BA1A1A` | `rgb(186, 26, 26)` | Primary emergency call buttons (`إنهاء الاتصال`), Level 1 Ambulance card (`المستوى الأول — الإسعاف`), urgent `طلب مساعدة` dashboard tile, header `طوارئ SOS` pill | 
| `emergency-red-bright` | `#DC2626` | `rgb(220, 38, 38)` | Pulsing ambulance beacon core, live SOS floating action button (`*`), unread notification badge dot | 
| `emergency-red-dark` | `#93000A` | `rgb(147, 0, 10)` | Destructive action text (`إلغاء ربط الحساب`, `حذف الدواء من قائمتي`) and deep crimson icon fills | 
| `soft-rose-container` | `#FFDAD6` | `rgb(255, 218, 214)` | Soft destructive button fill (`تسجيل الخروج`, `حذف الدواء من قائمتي`, `إلغاء ربط الحساب`), emergency contact icon container (`جهة الاتصال للطوارئ`), outer pulsing rings on SOS screen | 
| `clinical-stable-green` | `#10B981` | `rgb(16, 185, 129)` | Active online indicator dots (`مترابطون الآن`, `نشط • التنبيهات مفعلة`, camera ready dot), normal vital status badges (`طبيعي`, `سليمة`, `تم التناول`) | 
| `clinical-mint-accent` | `#34D399` | `rgb(52, 211, 153)` | Secondary positive status indicators and verified health check accents | 

### 2.4 Neutral Surfaces, Text Hierarchy & Borders

| Token Name | Hex Code | RGB Value | Visual Role & Component Usage | 
| ----- | ----- | ----- | ----- | 
| `scaffold-background` | `#F7F9FB` | `rgb(247, 249, 251)` | Default app screen background across all 37 screens (soft cool medical off-white that reduces glare for elderly eyes) | 
| `card-surface-white` | `#FFFFFF` | `rgb(255, 255, 255)` | Elevated cards, modals, bottom navigation bar surface, active segmented toggle button, input fields on tinted cards | 
| `surface-container-low` | `#F2F4F6` | `rgb(242, 244, 246)` | Text input field fills, inactive segmented control track, secondary button fill (`أجّل التذكير`, `إلغاء والعودة`), completed medication card surface | 
| `surface-container-mid` | `#ECEEF0` | `rgb(236, 238, 240)` | Secondary chip backgrounds, subtle card footers, disabled or read-only containers | 
| `surface-container-high` | `#E6E8EA` | `rgb(230, 232, 234)` | Inactive step indicators, skeleton dividers, subtle icon circles | 
| `text-primary-ink` | `#191C1E` | `rgb(25, 28, 30)` | Primary card titles, patient/doctor names, vital readings (`120/80`, `72`, `98%`, `36.6°`), form input values | 
| `text-slate-dark` | `#0F172A` | `rgb(15, 23, 42)` | High-contrast section headers and modal titles | 
| `text-body-secondary` | `#43474F` | `rgb(67, 71, 79)` | Standard body copy, descriptions, form labels, medication instructions, FAQ questions | 
| `text-muted-caption` | `#737780` | `rgb(115, 119, 128)` | Timestamps, subtitles, helper text, unit labels (`ملم زئبق`, `نبضة / دقيقة`), inactive bottom-nav labels | 
| `text-placeholder` | `#9CA3AF` | `rgb(156, 163, 175)` | Input placeholders (`اكتب اسمك الثلاثي`, `أدخل كلمة المرور الجديدة`, `ابحث بالاسم أو رقم ID`) | 
| `border-outline` | `#C3C6D0` | `rgb(195, 198, 208)` | Input field borders, unselected radio/checkbox circles, card hairline outlines | 
| `divider-hairline` | `#E5E7EB` | `rgb(229, 231, 235)` | List item separators and internal card horizontal rules | 

## 3. Typography & Elderly Accessibility Font System

### 3.1 Font Family Stack

The UI uses a clean, high-legibility geometric Arabic sans-serif typeface with open counters and distinct letterforms so older users can read vowel marks (`تشكيل` such as `سَنَد`) and dosage instructions effortlessly:

* **Primary Arabic UI Font:** `Cairo`, `Tajawal`, or `IBM Plex Sans Arabic` (fallback: `Noto Sans Arabic`, `sans-serif`)

* **Latin & Numeric Display Font (Vitals, Timestamps, Codes, Phone Numbers):** `Plus Jakarta Sans` or `Inter` (tabular numerals enabled: `font-variant-numeric: tabular-nums`)

* **Numeral System:** Supports both Eastern Arabic numerals (`٠١٢٣٤٥٦٧٨٩` used in patient medication timelines, dates like `١٤ رجب`, and doctor summary KPIs `٢٤`, `٥`, `٣`) and Western Arabic numerals (`0123456789` used in clinical vital measurements `120/80`, `150/95 mmHg`, `98%`, timers `00:08`, and IDs `SND-84920`).

### 3.2 Typographic Scale (Extracted from Figma Artboards)

| Style Token | Font Size (`px`) | Line Height | Font Weight | Tracking / Alignment | Primary Usage Across Screens | 
| ----- | ----- | ----- | ----- | ----- | ----- | 
| `display-vital-xl` | `33.7px – 34px` | `1.15` | `800` (ExtraBold) | `-0.5px`, Center/Right | Large clinical vital readouts (`120/80`, `150/95`, `72`, `98%`, `36.6°`), Doctor dashboard KPI numbers (`٢٤`, `٥`, `٣`), Onboarding hero titles | 
| `headline-screen-lg` | `26px – 28px` | `1.25` | `700` (Bold) | `0px`, Right/Center | Top-level screen headlines (`السجل الصحي`, `أدويتي`, `مرضاي`, `إضافة شخص`, `أهلاً بعودتك`, `الاتصال بالإسعاف الوطني`) | 
| `title-page-md` | `21px – 22px` | `1.30` | `700` (Bold) | `0px`, Center/Right | Top App Bar titles (`إنشاء حساب مرافق`, `الملف الشخصي`, `تفاصيل الدواء`), user profile names (`عم أحمد المنشاوي`, `د. أحمد محمد`) | 
| `title-section-sm` | `18px – 20px` | `1.35` | `700` (Bold) | `0px`, Right | Section headers (`المعلومات الشخصية`, `الجدول الزمني لليوم`, `تنبيهات المرضى`, `اتكلم مع سند`), primary card headings | 
| `body-emphasized-lg` | `16px – 17px` | `1.45` | `600` / `700` | `0px`, Right | Primary button labels (`إنشاء الحساب`, `تأكيد الكود`), form input text, medication names (`باراسيتامول 500 مجم`, `كونكور Concor`) | 
| `body-default-md` | `14px – 15.5px` | `1.55` | `400` / `500` | `0px`, Right | Card descriptions, onboarding subtitles, doctor clinical notes, chat messages, FAQ items, form field labels | 
| `label-badge-sm` | `12px – 13.5px` | `1.40` | `600` (SemiBold) | `0px`, Center/Right | Status pills (`في انتظار التأكيد`, `طبيب معتمد`, `مستقر`), quick-reply chips, helper notes, unit subtitles | 
| `caption-nav-xs` | `10.5px – 11.5px` | `1.30` | `500` / `600` | `0px`, Center | Bottom navigation bar tab labels (`الرئيسية`, `الأدوية`, `SOS`, `السجل`, `الإعدادات`), timestamps, legal footer copy | 

## 4. Layout Grid, Styling Rules & Core UI Components

### 4.1 Viewport & Grid System

* **Mobile Canvas Widths:** Standard mobile viewports of `390px`, `406px`, `414px`, `426px`, and `430px` (`466px` on the framed Login preview).

* **Scrollable Vertical Heights:** From fixed single-screen heights (`780px–848px` for Splash, Onboarding, and SOS Live Call screens) up to rich long-scroll clinical views (`1685px–2568px` for AI Prescription OCR Review, Add Medication, and Settings).

* **Horizontal Page Margin:** `16px–20px` consistent outer padding on both left and right edges.

* **Vertical Section Spacing:** `20px–24px` between major sections; `12px–16px` gap between stacked cards within a list.

* **Card Grid Layouts:**

  * **1-Column Full-Width Stack:** Medication timeline cards, chat threads, settings groups, patient directory cards.

  * **2x2 Grid:** Health Record vitals (`ضغط الدم`, `النبض`, `نسبة الأكسجين`, `درجة الحرارة`) and Patient Summary cards (`الحالة المزمنة`, `التخصص المتابع`, `آخِر مراجعة`, `الخطة العلاجية`).

  * **3-Column Row:** Doctor Portal top KPI summary (`مرضاي ٢٤`, `مواعيد اليوم ٥`, `تنبيهات مهمة ٣`) and Live Call action controls (`مكبر الصوت`, `كتم الصوت / إرسال SMS بديل`, `مشاركة السجل / تتبع الموقع`).

### 4.2 Border Radius, Borders & Elevation Shadows

* **Cards & Containers:** `16px–20px` border radius (`border-radius: 16px`), `1px solid #E5E7EB` or `#F2F4F6` subtle border, soft ambient elevation `0 4px 16px rgba(0, 37, 78, 0.05)`.

* **Hero & Modal Cards:** `24px` border radius with deeper elevation `0 10px 28px rgba(0, 37, 78, 0.12)`.

* **Primary & Secondary Buttons:** `14px–16px` rounded rectangle (`52px–56px` height) or full pill (`9999px`) on call screens.

* **Input Fields:** `12px–14px` border radius, `48px–54px` height, `#F2F4F6` or `#FFFFFF` background with `1px solid #C3C6D0` default outline and `2px solid #00254E` active focus ring.

* **Status Badges & Filter Chips:** Full pill radius (`9999px`), `6px 14px` internal padding.

* **Leading Right-Edge Accent Bar (RTL Card Signature):** Many clinical and timeline cards feature a `5px` solid vertical indicator bar along their right border:

  * `#F0BF56` (Gold): Pending medication confirmation, active family alert, or patient needing follow-up.

  * `#2060A3` (Medical Blue): Upcoming scheduled dose, verified doctor connection, or confirmed appointment.

  * `#C3C6D0` (Grey): Completed dose (`مكتملة`).

### 4.3 Signature UI Components

1. **Top App Header (`شريط العنوان العلوي`):**

   * **Internal Sub-Screens:** Right-aligned circular back button (`←` inside a `#F2F4F6` `40px` circle), centered bold page title (`20px–22px`), and left-aligned dark navy user profile icon (`36px` circle `#00254E`).

   * **Main Tab Screens (Patient & Doctor):** Right-aligned SANAD logo + brand title (`سند` with gold `SANAD` pill and subtitle `معك في كل خطوة`, or `سَنَد الطبيب — عيادة القلب الرقمية` with doctor avatar), and left-aligned notification bell with red unread dot (`#DC2626`) plus profile button.

2. **Bottom Navigation Bar (`شريط التنقل السفلي`):**

   * **Patient Portal (5 Tabs — Screens 14, 15, 16, 17, 26):** Right-to-left order: `الرئيسية` (Home), `الأدوية` (Medications), **Central Raised `SOS` Button** (`56px` `#00254E` navy circle with gold `*` asterisk and white `SOS` label elevated in a white circular cutout), `السجل` (Health Record), and `الإعدادات` (Settings).

   * **Doctor Portal (4 Tabs — Screens 34, 35, 36, 37):** Right-to-left order: `الرئيسية` (Home), `المرضى` (Patients), `المواعيد` (Appointments), and `الإعدادات` (Settings), paired with a floating blue chat FAB (`#2060A3`) showing a red unread message count badge (`4` / `٤`).

3. **Arabic Voice Assistant Card (`اتكلم مع سند — مساعدك الصوتي`):**

   * Deep navy gradient container (`linear-gradient(135deg, #00254E 0%, #001C39 100%)`), gold badge `مساعدك الصوتي`, gold audio waveform bars, large `64px` circular gold microphone button (`#F0BF56`), and tappable Egyptian Arabic prompt chips (`"امتى ميعاد دوا الضغط؟"`, `"سجل قراءة السكر 125"`).

4. **AI Prescription OCR Review Cards (`مراجعة بيانات الروشتة`):**

   * Displays the scanned paper prescription thumbnail (`ممسوحة`) with doctor name and timestamp, followed by expandable extracted medication cards.

   * **High-Confidence Extraction (`الدواء الأول: كونكور`):** Tagged with a blue `جاهز للتأكيد` badge and pre-filled dosage, frequency, meal timing (`بعد الأكل`), and chronic toggle (`علاج مستمر (دائم)`).

   * **Low-Confidence / Handwriting Ambiguity (`الدواء الثاني: ميتفورمين`):** Highlighted with an amber warning header, dark amber badge `⚠ يحتاج إكمال`, explanatory AI notice (`لم يتعرف الذكاء الاصطناعي على تركيز هذا الدواء لوجود تشويش بخط الطبيب`), required concentration input, and quick-select dosage chips (`500 ملجم`, `850 ملجم`, `1000 ملجم`).

### 4.4 Ready-to-Use CSS Custom Properties (`:root`)

```css
:root {
  /* Brand Navy & Medical Blue */
  --sanad-navy-primary: #00254E;
  --sanad-navy-dark: #001C39;
  --sanad-navy-deepest: #001B3C;
  --sanad-navy-secondary: #123B6D;
  --sanad-blue-interactive: #2060A3;
  --sanad-blue-deep: #004883;
  --sanad-blue-container: #D4E3FF;
  --sanad-blue-accent: #A8C8FF;

  /* Warm Gold & Amber Care Tokens */
  --sanad-gold-primary: #F0BF56;
  --sanad-gold-medium: #D4A63F;
  --sanad-gold-border: #CB9E38;
  --sanad-amber-badge: #FFDEA1;
  --sanad-cream-surface: #FFF4DC;
  --sanad-on-amber: #5C4300;
  --sanad-on-amber-deep: #322300;

  /* Semantic Emergency & Clinical Status */
  --sanad-sos-crimson: #BA1A1A;
  --sanad-sos-bright: #DC2626;
  --sanad-sos-dark: #93000A;
  --sanad-rose-container: #FFDAD6;
  --sanad-stable-green: #10B981;

  /* Neutral Surfaces, Text & Borders */
  --sanad-bg-scaffold: #F7F9FB;
  --sanad-surface-card: #FFFFFF;
  --sanad-surface-input: #F2F4F6;
  --sanad-surface-muted: #ECEEF0;
  --sanad-text-primary: #191C1E;
  --sanad-text-body: #43474F;
  --sanad-text-muted: #737780;
  --sanad-text-placeholder: #9CA3AF;
  --sanad-border-outline: #C3C6D0;
  --sanad-divider: #E5E7EB;

  /* Typography & Layout */
  --sanad-font-arabic: 'Cairo', 'Tajawal', 'IBM Plex Sans Arabic', sans-serif;
  --sanad-font-numeric: 'Plus Jakarta Sans', 'Inter', sans-serif;
  --sanad-radius-card: 16px;
  --sanad-radius-hero: 24px;
  --sanad-radius-button: 14px;
  --sanad-radius-pill: 9999px;
}

```

## 5. System Architecture & Master Flowchart Specification

Based on the attached system diagram (`SMART HEALTHCARE ASSISTANT FOR ELDERLY PEOPLE — SYSTEM FLOWCHART`), the core runtime lifecycle operates across five interconnected loops:

```mermaid
flowchart TD
    START([START]) --> OPEN[Open app / Sign in]
    OPEN --> ROLE{Select role}

    ROLE --> ELDERLY[Elderly user]
    ROLE --> CAREGIVER[Family / Caregiver]
    ROLE --> DOCTOR["Doctor (optional MVP role)"]

    ELDERLY --> PROFILE["Create / update profile\nEmergency contacts + consent"]
    PROFILE --> DASHBOARD
    CAREGIVER --> DASHBOARD
    DOCTOR --> DASHBOARD

    DASHBOARD["Main dashboard\nToday • Medicines • Health records • SOS"]

    %% Branch 1: Medication Schedule & Adherence Loop
    DASHBOARD --> MED_SCHED["Medication schedule\nAdd medicine, dose, time, instructions"]
    MED_SCHED --> DOSE_DUE{Is a dose due?}
    DOSE_DUE -- Yes --> SEND_REM["Send reminder\nPush notification + Arabic voice prompt"]
    DOSE_DUE -- "No / later" --> DASHBOARD
    SEND_REM --> CONFIRM_DOSE{User confirms dose?}
    CONFIRM_DOSE -- Yes --> RECORD_TAKEN["Record dose as TAKEN\nSave timestamp"]
    CONFIRM_DOSE -- No --> GRACE{"Grace period expires?\nMark dose MISSED"}
    GRACE -- "Not yet" --> SEND_REM
    GRACE -- Yes --> NOTIFY_MISSED["Notify caregiver\nMedicine + time + status"]
    RECORD_TAKEN --> AUDIT_LOG
    NOTIFY_MISSED --> AUDIT_LOG

    %% Branch 2: Health Records & Vitals Loop
    DASHBOARD --> HEALTH_REC["Enter / view health records\nBP, pulse, SpO2, temperature, notes"]
    HEALTH_REC --> AUDIT_LOG

    %% Branch 3: Arabic Voice Assistant Loop
    DASHBOARD --> VOICE_CMD["Arabic voice command\nSupported intents only"]
    VOICE_CMD --> CMD_OK{Command understood?}
    CMD_OK -- Yes --> SPEAK_ACT["Speak confirmation / perform action\nor show simple help options"]
    CMD_OK -- "No: clarify" --> SPEAK_ACT
    SPEAK_ACT --> AUDIT_LOG

    %% Branch 4: Emergency SOS & Settings Loop
    DASHBOARD --> SOS_CHECK{"SOS pressed / voice SOS detected?"}
    SOS_CHECK -- Yes --> CONFIRM_SOS["Confirm emergency if possible\nSend SOS + location (permission required)"]
    CONFIRM_SOS --> NOTIFY_SOS["Notify caregiver(s)\nCall shortcut + alert status"]
    NOTIFY_SOS --> AUDIT_LOG
    SOS_CHECK -- No --> SETTINGS["Settings: language, font size,\nnotification permissions, privacy"]
    SETTINGS --> DASHBOARD

    %% Audit & Exit
    AUDIT_LOG["Store event securely\nMedication / health / SOS audit log"] --> EXIT([Continue monitoring / EXIT])

```

### Key Operational Flows in the System Flowchart

1. **Role-Gated Onboarding & Consent:** Upon launching the app (`Open app / Sign in`), the user selects their role (`Select role`): **Elderly user**, **Family / Caregiver**, or **Doctor (optional MVP role)**. Elderly users create or update their profile with emergency contacts and data-sharing consent before entering the **Main dashboard (`Today • Medicines • Health records • SOS`)**.

2. **Medication Schedule & Grace-Period Escalation Loop:** Users or caregivers add medicines, doses, times, and meal instructions. When `Is a dose due?` evaluates to `Yes`, SANAD triggers a dual reminder (`Push notification + Arabic voice prompt`). If the user confirms (`User confirms dose? -> Yes`), the app records the dose as `TAKEN` with a timestamp. If unconfirmed (`No`), the system checks whether the grace period has expired (`Grace period expires?`): while `Not yet`, it re-prompts; once expired (`Yes`), it marks the dose `MISSED` and immediately alerts the linked caregiver (`Notify caregiver: Medicine + time + status`).

3. **Health Records & Clinical Vitals Logging:** From the dashboard, users enter or review vital signs (`BP, pulse, SpO2, temperature, notes`), which are validated against clinical stability ranges and written to the secure audit log.

4. **Arabic Voice Command Pipeline:** When the user speaks an Arabic voice command (`Supported intents only`), the NLP engine checks `Command understood?`. Whether matched immediately (`Yes`) or requiring disambiguation (`No: clarify`), the assistant speaks an Arabic confirmation, performs the requested action, or displays simple visual help options.

5. **Emergency SOS Detection & Location Dispatch:** Triggered either by tapping the physical/on-screen `SOS` button or via voice SOS detection (`SOS pressed / voice SOS detected? -> Yes`), SANAD confirms the emergency if possible, dispatches an SOS payload with live GPS coordinates (`permission required`), dials/notifies caregivers (`Notify caregiver(s): Call shortcut + alert status`), and logs the event. If `No` emergency is active, users can adjust accessibility and privacy settings (`Settings: language, font size, notification permissions, privacy`) and return to the dashboard.

6. **Unified Encrypted Audit Log:** Every medication confirmation, missed-dose escalation, vital sign entry, voice action, and SOS dispatch converges into `Store event securely: Medication / health / SOS audit log` before continuing background monitoring (`Continue monitoring / EXIT`).

## 6. Logical User Journey Across the 7 Functional Modules

While the PDF export contains 37 artboards ordered by Figma canvas placement, the complete application experience is organized into **7 logical modules**:

| Module | Functional Scope | Included PDF Page Numbers | Target User Role | 
| ----- | ----- | ----- | ----- | 
| **Module 1: Brand Splash & 3-Step Onboarding** | App launch, value proposition walkthrough (Medications, Family Connection, Emergency Safety) | **Pages 24 → 23 → 22 → 21** | All Users | 
| **Module 2: Authentication, Role Registration & Account Recovery** | Login (Email/Phone/Biometrics), Role Selector, Patient Sign-Up, Caregiver Sign-Up, Doctor Sign-Up with Credential Upload, Forgot Password, 4-Digit OTP Verification, New Password Creation | **Pages 20, 19, 18, 1, 33, 8, 7, 2** | Patient, Caregiver, Doctor | 
| **Module 3: Patient Home Dashboard, Medication Management & AI Prescription OCR** | Personalized greeting, next dose quick card, Arabic Voice Assistant, camera prescription scanner, AI OCR verification & ambiguity resolution, daily medication timeline, medication details & inventory, manual add medication form | **Pages 17, 16, 27, 28, 32** | Elderly Patient & Caregiver | 
| **Module 4: Health Record & Clinical Vitals (`السجل الصحي`)** | Real-time vital cards (BP, Pulse, SpO2, Temp), 7-day systolic stability curve, historical logs, doctor notes, and 1-tap PDF report export | **Page 15** | Elderly Patient & Caregiver | 
| **Module 5: 3-Tier Emergency SOS System (`نظام الطوارئ`)** | 3-Level SOS modal selector, Level 1 National Ambulance live call + GPS sharing (`30s`), Level 2 Doctor urgent consultation call, Level 3 Family Caregiver call + loud alert + SMS fallback | **Pages 6, 3, 5, 4** | Elderly Patient | 
| **Module 6: Care Circle, QR Linking, Chat & Account Settings** | Care team directory & search, Smart QR code scanner (`مسح رمز QR`), Linked Person Details (Doctor/Caregiver permissions), Healthcare Messages inbox & direct chat with 1-tap quick replies, Patient Profile & Medical QR (`SND-84920`), Edit Profile, Change Password, Settings & Accessibility, Help/FAQ, About SANAD | **Pages 26, 30, 25, 29, 31, 9, 10, 13, 14, 11, 12** | Elderly Patient & Caregiver | 
| **Module 7: Doctor Clinical Portal (`سَنَد الطبيب`)** | Doctor Home Dashboard (`عيادة القلب الرقمية`), clinical alerts & today's appointments, Linked Patients Directory (`مرضاي — 24 مريضاً`), Patient Clinical File (`أحمد محمود`), Appointments Calendar & Schedule (`المواعيد`) | **Pages 37, 35, 34, 36** | Doctor (`طبيب`) | 

## 7. Complete Screen-by-Screen Directory (All 37 Screens in `6 screen.pdf`)

Every screen from the 37-page Figma PDF export is documented below in exact page order (`Page 1` through `Page 37`), detailing its Arabic title, viewport dimensions, visual components, and flow transitions.

### Page 1 — Caregiver Account Registration (`إنشاء حساب مرافق`)

* **Viewport:** `406 × 1685 px` | **Module:** Authentication & Registration

* **Purpose:** Specialized onboarding form for a family member or professional nurse/caregiver registering to monitor an elderly patient.

* **UI Components & Flow:**

  * **Section 1 — Caregiver Type (`١ نوع صفة المرافق` - Exclusive Single Choice):** Two large selection cards: `أحد أفراد الأسرة` (Family Member — selected with `#00254E` border and gold checkmark) and `ممرض أو مقدم رعاية` (Nurse or Professional Caregiver).

  * **Section 2 — Personal Information (`٢ المعلومات الشخصية`):** 2x2 relationship selector grid (`ابن أو ابنة` selected in `#00254E`, `زوج أو زوجة`, `أخ أو أخت`, `قريب آخر`), Full Name input (`اكتب اسمك الثلاثي`), Age (`مثال: 38`) and Gender toggle (`ذكر` / `أنثى`), Contact method switcher (`رقم الهاتف` with `+20` Egypt prefix `01X XXXX XXXX` or `البريد الإلكتروني`), Password (`٨ رموز على الأقل`), and Confirm Password.

  * **Footer:** Warm cream family privacy notice (`خصوصية عائلية مصونة`), primary navy CTA `إنشاء الحساب ←`, and login link `لديك حساب بالفعل؟ تسجيل الدخول` (navigates to **Page 20** or **Page 7** for OTP verification).

### Page 2 — Create New Password (`إنشاء كلمة مرور جديدة`)

* **Viewport:** `406 × 1057 px` | **Module:** Account Recovery (Step 3)

* **Purpose:** Final step of password recovery after OTP verification.

* **UI Components & Flow:**

  * **Progress Stepper:** Shows `التحقق` (Verified with blue checkmark) connected to active Step `3 كلمة المرور`.

  * **Header & Tip:** Navy lock-refresh hero icon with gold shield badge, title `أنشئ كلمة مرور جديدة`, and warm cream `نصيحة سند` card advising the user to combine a loved one's name with a memorable birth year.

  * **Form & Validation Checklist:** `كلمة المرور الجديدة` and `تأكيد كلمة المرور` inputs, live 3-item validation card (`شروط كلمة المرور لسلامتك`: 8+ characters, at least 1 letter and 1 number, matches confirmation), primary CTA `حفظ كلمة المرور الجديدة` (disabled slate-blue `#7C93AB` until rules pass), and encryption footer.

### Page 3 — Level 1 Emergency: National Ambulance Call (`الاتصال بالإسعاف الوطني`)

* **Viewport:** `390 × 843 px` | **Module:** 3-Tier Emergency SOS (Level 1)

* **Purpose:** Active emergency dispatch screen connecting the patient to the nearest ambulance center while broadcasting live GPS coordinates.

* **UI Components & Flow:**

  * **Live Location Card (`موقع الاستجابة المباشر`):** Displays blue `• مُشترك الآن` status and confirmed street address pill (`شارع 9، المعادي، القاهرة (إحداثيات مؤكدة)`).

  * **Pulsing Emergency Beacon:** Concentric soft rose rings (`#FFDAD6`) surrounding a `#BA1A1A` crimson circle with an ambulance-check icon, red status title `جارٍ الاتصال بالإسعاف...`, and live call timer `00:08`.

  * **Reassurance & Action:** Soft blue banner (`#D4E3FF`) confirming that an instant alert is also being sent to the family caregiver (`يرجى البقاء في مكان آمن والهدوء، سيتم إرسال إشعار فوري لمرافقك العائلي أيضًا`), and a white pill button with red text `إنهاء الاتصال` to cancel/end the call.

### Page 4 — Level 3 Emergency: Family Caregiver Call (`الاتصال بالمرافق`)

* **Viewport:** `390 × 848 px` | **Module:** 3-Tier Emergency SOS (Level 3)

* **Purpose:** Direct emergency call and high-priority alert dispatch to the primary family caregiver.

* **UI Components & Flow:**

  * **Header Badge:** Pill badge `• المستوى الثالث: إشعار واتصال بالعائلة` and title `الاتصال بالمرافق`.

  * **Caregiver Identity:** Circular photo of caregiver and elderly father with blue verified badge, name `محمد أحمد`, role pill `المرافق العائلي (الابن) - المسؤول الأساسي`, and status pill `• جارٍ الاتصال بالمرافق... (00:03)`.

  * **Alert Confirmation Card:** White card with gold bell icon (`تم إرسال إشعار فوري — تم إرسال تنبيه طارئ بصوت مرتفع ورسالة بموقعك الحالي إلى هاتف المرافق`).

  * **3-Tile Action Row & End Button:** `مكبر الصوت` (Speaker), `إرسال SMS بديل` (Fallback SMS), `تتبع الموقع •` (Live Location Tracking), and full-width `#BA1A1A` red pill CTA `إنهاء الاتصال`.

### Page 5 — Level 2 Emergency: Urgent Doctor Consultation (`المستوى الثاني: استشارة عاجلة`)

* **Viewport:** `390 × 846 px` | **Module:** 3-Tier Emergency SOS (Level 2)

* **Purpose:** Priority encrypted voice call to the patient's linked physician, automatically recorded into the patient's medical record.

* **UI Components & Flow:**

  * **Header:** Right status `• المستوى الثاني: استشارة عاجلة` and left badge `اتصال آمن`.

  * **Doctor Profile Card:** Doctor portrait with medical cross badge, name `د. أحمد محمد`, specialty `طبيبك الخاص — استشاري أمراض الباطنة`, call timer box `جارٍ الاتصال بالطبيب... • 00:06`, and warm cream notice (`مكالمة صوتية عالية الأولوية مشفرة ومسجلة تلقائياً في سجلك الطبي لضمان الرعاية`).

  * **Controls:** 3 action tiles (`مكبر الصوت (مفعل)` highlighted in `#80B6FE`, `كتم الصوت`, `مشاركة السجل`) and full-width `#BA1A1A` red CTA `إنهاء الاتصال`.

### Page 6 — 3-Tier Emergency SOS Selector Modal (`قائمة مستويات الطوارئ الثلاثة`)

* **Viewport:** `390 × 812 px` | **Module:** 3-Tier Emergency SOS Entry Point

* **Purpose:** Bottom-sheet / modal overlay triggered when the user presses the central `SOS` button or red `طلب مساعدة` card.

* **UI Components & Flow:**

  * **Level 1 Card (Solid Crimson `#DC2626`):** `المستوى الأول — الإسعاف` with white countdown pill `30 ث` (`الاتصال بالإسعاف في حالة الطوارئ الطبية`) -> navigates to **Page 3**.

  * **Level 2 Card (White `#FFFFFF` with `#C3C6D0` border):** `المستوى الثاني — الطبيب` (`الاتصال بطبيبك المرتبط بحسابك`) -> navigates to **Page 5**.

  * **Level 3 Card (White `#FFFFFF` with `#C3C6D0` border):** `المستوى الثالث — المرافق` (`الاتصال بالمرافق أو الشخص المسؤول عن رعايتك`) -> navigates to **Page 4**.

  * **Cancel Button:** Bottom grey-bordered pill `إلغاء` (`#F2F4F6`) to dismiss safely.

### Page 7 — Account OTP Verification (`التحقق من الحساب`)

* **Viewport:** `418 × 982 px` | **Module:** Authentication & Account Recovery

* **Purpose:** 4-digit OTP code verification screen sent via SMS or email.

* **UI Components & Flow:**

  * **Destination Card:** Shows phone number `+966 50 *** 4567` with a `تغيير الوسيلة؟` link to switch delivery channel.

  * **OTP Inputs & Timer:** Four large `64 × 64 px` white rounded input squares, countdown pill `لم يصلك الكود؟ إعادة الإرسال خلال 00:53`, and primary navy CTA `تأكيد الكود ←` (navigates to **Page 2** for password reset or **Page 17** after registration).

  * **Elderly Support Card (`تواجه مشكلة في استلام الكود؟`):** Offers direct 1-tap assistance via `الاتصال بالدعم` (Call Support) or `إشعار المرافق` (Notify Family Caregiver to help verify).

### Page 8 — Forgot Password (`نسيت كلمة المرور`)

* **Viewport:** `418 × 909 px` | **Module:** Account Recovery (Step 1)

* **Purpose:** Warm, stress-free account recovery screen tailored for older adults (`لا تقلق يا غالي، أدخل رقم هاتفك أو بريدك المسجل وسنرسل لك رمزاً سهلاً للدخول`).

* **UI Components & Flow:**

  * **Input:** `البريد الإلكتروني أو رقم الهاتف` (`name@email.com أو 0501234567`) with helper hint (`يمكنك كتابة رقم الهاتف مباشرة بـ 05 أو +966`).

  * **Family Assisted Recovery Card (`تحتاج لمساعدة إضافية؟`):** Warm cream card allowing the elderly user to ping their linked family caregiver (`أحمد المنصور`) via `إرسال تنبيه للمرافق العائلي` to recover the account remotely.

  * **Actions & Voice Help:** Primary navy CTA `إرسال كود التحقق ←` (navigates to **Page 7**), voice guidance link `استمع للإرشادات الصوتية بصوت واضح`, `تذكرت كلمة المرور؟ تسجيل الدخول`, and toll-free hotline pill `مساعدة فورية؟ اتصل بنا مجاناً: 800-سند`.

### Page 9 — Patient Personal Profile & Medical QR (`الملف الشخصي`)

* **Viewport:** `406 × 1723.8 px` | **Module:** Profile & Settings

* **Purpose:** Displays the patient's verified identity, instant-share Medical QR Code, personal details, and emergency contact.

* **UI Components & Flow:**

  * **Active Caregiver Sync Banner:** Warm cream banner at top confirming `المرافق النشط: د. طارق المنشاوي — تم التحقق ومزامنة السجل الطبي قبل 12 دقيقة`.

  * **Hero Identity & QR Card:** Top gold-to-navy accent bar, circular photo of `عم أحمد المنشاوي` with blue verified checkmark, SANAD ID badge `معرّف سند: SND-84920`, scannable QR code (`رمز الاستجابة السريعة لمشاركة الملف مع الطبيب والمرافق المعتمد فوراً`), `مشاركة الرمز الطبي` link, and full-width navy CTA `تعديل الملف الشخصي` (navigates to **Page 10**).

  * **Verified Personal Details (`قسم المعلومات الشخصية — موثقة رسمياً`):** Full Name (`أحمد بن عبد الرحمن المنشاوي`), Phone (`+966 50 123 4567` with copy button), Email (`ahmed.almanshawi@email.com`), 2-column row for Date of Birth (`15 مارس 1952 (72 سنة)`) and Gender/Blood Type (`ذكر — فصيلة الدم O+`), Emergency Contact card (`جهة الاتصال للطوارئ — الابن: د. طارق المنشاوي (0559988771)` with soft rose `*` icon), and privacy assurance card (`أمان بياناتك أولويتنا`).

### Page 10 — Edit Personal Profile (`تعديل الملف الشخصي`)

* **Viewport:** `406 × 1243 px` | **Module:** Profile & Settings

* **Purpose:** Editable form for updating the patient's profile photo, name, phone, email, birth date, and emergency contact.

* **UI Components & Flow:**

  * **Family Supervisor Banner:** Warm cream banner `حساب موثّق مع المشرف العائلي — الابن: م. فيصل المنشاوي`.

  * **Avatar Upload:** Circular profile photo with navy camera overlay button and pill `تغيير الصورة الشخصية`.

  * **Editable Fields:** Full Name (`أحمد بن عبد الرحمن المنشاوي`), Verified Phone (`+966 50 123 4567`), Email (`ahmed.almanshawi@email.com`), Date of Birth (`1954-03-15` with auto-calculated age `العمر المحسوب: ٧٢ عاماً`), and navigable Emergency Contact card (`جهة اتصال الطوارئ — مفعلة وتتلقى الإشعارات الدوائية`).

  * **Action Buttons:** Primary navy CTA `✓ حفظ التعديلات` and secondary grey CTA `✕ إلغاء والعودة` (returns to **Page 9**).

### Page 11 — Help & Technical Support (`المساعدة والدعم`)

* **Viewport:** `406 × 1319 px` | **Module:** Support & Information

* **Purpose:** Dedicated elderly support hub combining 24/7 human assistance channels with an expandable Arabic FAQ.

* **UI Components & Flow:**

  * **Hero Support Card:** Deep navy gradient card with gold headset icon, pill `دعم مدار الساعة`, title `فريق سَنَد في خدمتك`, and badges `رعاية مخصصة لكبار السن` & `استجابة فورية`.

  * **Direct Support Channels (`قنوات المساعدة المباشرة`):**

    1. `التواصل مع الدعم الفني` (Live chat with a support representative — blue icon).

    2. `الإبلاغ عن مشكلة` (Simplified issue reporting form — soft rose warning icon).

    3. `إرسال استفسار` (Send a message to the care team — soft gold question icon).

  * **Frequently Asked Questions (`الأسئلة الشائعة — إرشادات سهلة`):** 5 accordion cards covering how to add medications, how to link a doctor or caregiver, how to use the `SOS` button, how to scan a prescription with the camera, and how to contact the doctor.

### Page 12 — About the Application (`حول التطبيق`)

* **Viewport:** `406 × 2099 px` | **Module:** Support & Information

* **Purpose:** Product overview, version badge, core feature showcase, mission statement, and legal/privacy policies.

* **UI Components & Flow:**

  * **Certification Banner & Brand Card:** Warm cream `منصة صحية معتمدة وآمنة` banner, centered SANAD logo card (`سَنَد — SANAD HEALTHCARE`), tagline `مساعدك الصحي الذكي لحياة أكثر أمانًا وراحة`, and version pill `• الإصدار 1.0.0`.

  * **5 Core Feature Cards (`نبذة عن تطبيق سند`):**

    1. `تذكير ذكي بمواعيد الأدوية` (Navy icon `#00254E`).

    2. `ربط مباشر بالمرافقين والأطباء` (Medical Blue icon `#2060A3`).

    3. `نظام استغاثة ونجدة فورية (SOS)` (Soft Rose icon `#FFDAD6` / `#BA1A1A`).

    4. `قراءة الروشتات الطبية ذكياً` (Warm Gold icon `#F0BF56`).

    5. `مساعد صوتي وسهولة وصول فائقة` (Soft Blue icon `#D4E3FF`).

  * **Mission Quote & Legal Links (`الخصوصية والشروط القانونية`):** Soft blue quote banner, navigable rows for `سياسة الخصوصية وحماية البيانات`, `شروط وأحكام الاستخدام`, and `إخلاء المسؤولية الطبية والاستشارات`, plus copyright footer `تطبيق سنَد للرعاية الصحية الذكية © 2025`.

### Page 13 — Change Password (`تغيير كلمة المرور`)

* **Viewport:** `406 × 1363 px` | **Module:** Profile & Security Settings

* **Purpose:** Allows an authenticated user to update their current password from within Settings.

* **UI Components & Flow:**

  * **Security Banner:** Warm gold banner `سند للأمان الرقمي — حماية خصوصية ملفك الصحي وعائلتك`.

  * **Password Cards:** `كلمة المرور الحالية` input with `هل نسيت كلمة المرور؟` (navigates to **Page 8**) and `طلب مساعدة العائلة` links, `كلمة المرور الجديدة` input, `تأكيد كلمة المرور الجديدة` input, and `شروط كلمة المرور السليمة` checklist with a grandchild-birth-year memory tip.

  * **Actions:** Primary navy CTA `تغيير كلمة المرور` and secondary grey button `إلغاء والعودة` (returns to **Page 14**).

### Page 14 — Main Settings Hub (`الاعدادات`)

* **Viewport:** `430 × 2208 px` | **Module:** Profile, Care Team, Alerts & Accessibility Settings

* **Purpose:** Comprehensive central settings screen corresponding to the `الإعدادات` tab in the patient bottom navigation bar.

* **UI Components & Flow:**

  * **Top Split Summary Row:** Right card shows `الملف الشخصي` (`عم أحمد المنشاوي`, `٧٢ سنة • مستقر`, `تعديل الملف >` -> **Page 9/10**); Left card shows `معرّف الحساب` scannable QR code (`SND-84920`).

  * **Account & Security (`الحساب والأمان`):** `الملف الشخصي` (-> **Page 9**) and `تغيير كلمة المرور` (-> **Page 13**).

  * **Healthcare Team (`فريق الرعاية الصحية`):** `الطبيب المرتبط` (`د. أحمد محمد` -> **Page 25**), `المرافقون المعتمدون` (`محمد (الابن)` -> **Page 25**), and `إضافة شخص جديد` with `+ إضافة` navy pill (-> **Page 26**).

  * **Notification Settings (`إعدادات التنبيهات`):** Active blue toggles for `تذكير الأدوية` (`رنين بصوت ناطق واضح`) and `تنبيهات المواعيد`, plus `تنبيهات الطوارئ` (`صوت عالي` rose badge).

  * **Accessibility & Comfort (`إمكانية الوصول والراحة`):** `حجم الخط` (`كبير ومريح` blue pill) and `إعدادات الصوت` (`مستوى مرتفع` blue pill).

  * **Support & Information (`الدعم والمعلومات`):** `المساعدة والدعم الفني` (-> **Page 11**) and `حول تطبيق سند` (`الإصدار 2.4.0` -> **Page 12**).

  * **Logout & Bottom Nav:** Soft rose button `تسجيل الخروج` (`#FFDAD6` fill, `#93000A` text) and 5-tab Bottom Navigation Bar with `الإعدادات` active.

### Page 15 — Health Record & Clinical Vitals (`السجل الصحي`)

* **Viewport:** `430 × 1901 px` | **Module:** Health Record (`السجل` Tab)

* **Purpose:** Tracks daily vital signs, weekly blood pressure stability, historical logs, and physician recommendations, with 1-tap PDF export.

* **UI Components & Flow:**

  * **General Status Banner:** White card with leading right `#2060A3` accent bar: `الحالة العامة: مستقرة ومطمئنة • — تم التحديث اليوم • ٠٩:٣٠ ص`.

  * **2x2 Latest Vitals Grid (`آخر القراءات المسجلة — نموذج حي`):**

    1. `ضغط الدم` (Blood Pressure): **`120/80`** `ملم زئبق` — blue badge `مثالي`.

    2. `النبض` (Heart Rate): **`72`** `نبضة / دقيقة` — blue badge `طبيعي`.

    3. `نسبة الأكسجين` (SpO2): **`98%`** `تشبع SpO2` — amber badge `ممتاز`.

    4. `درجة الحرارة` (Temperature): **`36.6°`** `مئوية (C°)` — green-tinted badge `سليمة`.

  * **7-Day Weekly Stability Chart (`مستوى الاستقرار الأسبوعي — آخر ٧ أيام`):** Smooth blue line chart tracking `معدل الانقباضي (١١٨ - ١٢٤)` with `مستقر بنسبة ٩٧٪` across `السبت` to `اليوم`.

  * **Previous Logs (`السجلات السابقة`):** 3 historical entries (`أمس • ٠٧:٤٥ م`, `قبل يومين • ٠٨:١٥ ص` including fasting glucose `سكر صائم: 110`, and `قبل ٣ أيام • ٠٩:١٠ م`).

  * **Health Notes & PDF Export:** `ملاحظات صحية` with `+ إضافة` button, doctor note card from `د. أحمد الهاشمي (طبيب العائلة)` advising 15 minutes of light walking after Asr and regular water intake, full-width navy CTA `تصدير تقرير القياسات (PDF)`, and 5-tab Bottom Navigation Bar (`السجل` active).

### Page 16 — My Medications Timeline (`أدويتي`)

* **Viewport:** `430 × 1513.5 px` | **Module:** Medication Management (`الأدوية` Tab)

* **Purpose:** Daily medication tracker displaying adherence progress, voice logging shortcut, and chronological dose cards.

* **UI Components & Flow:**

  * **Header & Quick Add:** Title `أدويتي •` with soft blue button `+ إضافة دواء` (navigates to **Page 28**).

  * **Today's Progress Card (`أدوية اليوم — ٢ من ٤ جرعات`):** Encouraging message (`أنت تسير بشكل ممتاز! أتممت نصف جرعاتك لهذا اليوم`) and progress bar split between `الصباح (مكتمل)` and `المساء (متبقي ٢)`.

  * **Voice Shortcut Banner:** Dark navy banner `مساعد سند الصوتي — يمكنك قول: "يا سند سجل دواء الصباح"`.

  * **Chronological Timeline (`الجدول الزمني لليوم — الأربعاء، ١٤ رجب`):**

    1. **Pending Dose (Gold right accent bar `#F0BF56`):** `باراسيتامول ٥٠٠ مجم` (`قرص واحد بعد الإفطار مباشرة — ١٠:٠٠ صباحًا`), amber badge `في انتظار التأكيد`, primary navy CTA `✓ تم تناول الدواء`, and secondary grey button `أجّل التذكير (١٥ دقيقة)`.

    2. **Completed Dose (Grey surface `#F2F4F6`, grey right bar):** `فيتامين د ✓` (`كبسولة واحدة مع كوب ماء — تم التناول: بعد الغداء (٠١:٣٠ م)`), badge `مكتملة`.

    3. **Upcoming Dose (Blue right accent bar `#2060A3`):** `دواء المساء (ضغط الدم)` (`٠٨:٠٠ مساءً`), badge `الجرعة القادمة`, and high-volume/vibration alert notice (`سيتم تذكيرك بالصوت العالي والاهتزاز قبل الموعد بـ ١٥ دقيقة`).

  * **Footer:** Link `عرض تقرير الالتزام الأسبوعي` and 5-tab Bottom Navigation Bar (`الأدوية` active).

### Page 17 — Patient Home Dashboard (`الرئيسية — مرحبًا يا عم أحمد`)

* **Viewport:** `430 × 1916.2 px` | **Module:** Patient Home (`الرئيسية` Tab)

* **Purpose:** Primary landing screen for the elderly user after login, uniting next-dose actions, voice assistant, AI prescription camera, emergency SOS, and daily wellness habits.

* **UI Components & Flow:**

  * **Greeting Card:** Elderly user avatar with `مرحبًا يا عم أحمد 👋 — إزاي نقدر نساعدك النهارده؟` and current time `اليوم 10:00 ص`.

  * **Immediate Next Dose Card:** Amber pill `🔔 الجرعة القادمة الآن — 10:00 صباحًا`, `باراسيتامول 500 مجم` (`الجرعة: قرص واحد مع كوب ماء دافئ`), side-by-side buttons `✓ تم تناول الدواء` (`#00254E`) and `أجّل التذكير` (`#F2F4F6`). Tapping the card opens **Page 27**.

  * **Voice Assistant Hero Card (`اتكلم مع سند — مساعدك الصوتي`):** Large gold mic button (`اضغط واتكلم`) and prompt suggestions `"امتى ميعاد دوا الضغط؟"` and `"سجل قراءة السكر 125"`.

  * **AI Prescription Scanner Card (`قراءة الروشتة — جديد ذكي`):** Camera OCR feature card with full-width navy CTA `📷 تصوير الروشتة` (navigates to **Page 32**).

  * **Quick Actions Grid (`إجراءات سريعة — وصول فوري`):** 2 square tiles: right white card `سجلي الصحي — القراءات والملاحظات` (-> **Page 15**) and left crimson card `طلب مساعدة — التواصل وقت الطوارئ` (`#BA1A1A` -> **Page 6**).

  * **Daily Routine Checklist (`اقتراحات ليومك — مخصصة لروتينك`):** 3 checkable wellness habits (`اشرب مياه`, `وقت للحركة`, `وقت للراحة`), floating navy chat button with red notification dot (-> **Page 29**), and 5-tab Bottom Navigation Bar (`الرئيسية` active).

### Page 18 — Patient Account Registration (`إنشاء حساب المريض`)

* **Viewport:** `406 × 1037 px` | **Module:** Authentication & Registration

* **Purpose:** Streamlined, large-text sign-up form when the user selects the `مريض أو كبير سن` role on **Page 19**.

* **UI Components & Flow:**

  * **Fields:** Full Name (`اكتب اسمك بالكامل`), Age (`68 سنة`) and Gender selector (`✓ ذكر` active in `#00254E` vs `أنثى`), Registration method toggle (`هتسجّل باستخدام إيه؟`: `رقم الهاتف` active in `#00254E` with `🇪🇬 +20` and `010 1234 5678` vs `البريد الإلكتروني`), Password (`أنشئ كلمة مرور`), and Confirm Password (`أعد كتابة كلمة المرور`).

  * **Actions:** Primary navy CTA `إنشاء الحساب ←` (navigates to **Page 7** OTP verification -> **Page 17** Home) and footer link `لديك حساب بالفعل؟ تسجيل الدخول` (-> **Page 20**).

### Page 19 — Role Selection Screen (`إنشاء حساب جديد — كيف ستستخدم تطبيق سَنَد؟`)

* **Viewport:** `390 × 934 px` | **Module:** Authentication & Registration (Step 1 of 2)

* **Purpose:** Branches new users into their dedicated registration and portal flow.

* **UI Components & Flow:**

  * **Progress Header:** `الخطوة ١ من ٢: اختر صفتك` with `٥٠٪ مكتمل` amber badge and half-filled gold/navy progress bar.

  * **3 Role Selection Cards:**

    1. **Elderly / Patient (`مريض أو كبير سن`):** Selected state (`#00254E` border, leading right gold accent bar `#F0BF56`, navy checkmark, gold elderly-with-cane icon). Routes to **Page 18**.

    2. **Family / Caregiver (`فرد من العائلة أو مرافق`):** Soft blue hand-with-heart icon. Routes to **Page 1**.

    3. **Doctor / Healthcare Practitioner (`طبيب أو ممارس صحي`):** Soft blue stethoscope icon. Routes to **Page 33**.

  * **Footer:** Warm cream encryption notice, primary navy CTA `المتابعة لإكمال البيانات ←`, and login link `لديك حساب بالفعل؟ تسجيل الدخول` (-> **Page 20**).

### Page 20 — Sign In / Login (`أهلاً بعودتك — تسجيل الدخول`)

* **Viewport:** `466 × 910.5 px` | **Module:** Authentication

* **Purpose:** Unified login screen supporting Email, Phone Number, and Biometric (Fingerprint / Face ID) sign-in.

* **UI Components & Flow:**

  * **Brand Header:** SANAD logo, warm gold pill `معك في كل خطوة`, title `أهلاً بعودتك`.

  * **Method Switcher & Inputs:** Segmented toggle (`البريد الإلكتروني` active in `#00254E` vs `رقم الهاتف`), Email input (`example@domain.com`), Password input with `نسيت كلمة المرور؟` link (-> **Page 8**), and checked `تذكّر تسجيل الدخول على هذا الجهاز` box.

  * **Actions:** Primary navy CTA `تسجيل الدخول ←` (-> **Page 17** for Patient/Caregiver or **Page 37** for Doctor), secondary biometric button `الدخول ببصمة الإصبع أو الوجه` with gold fingerprint icon, and sign-up link `ليس لديك حساب؟ إنشاء حساب جديد` (-> **Page 19**).

### Page 21 — Onboarding Step 3 of 3: Emergency Safety (`أمانك يهمنا`)

* **Viewport:** `390 × 780 px` | **Module:** Onboarding Walkthrough (Step 3)

* **Purpose:** Final onboarding screen highlighting 1-tap emergency response and protected location sharing.

* **UI Components & Flow:**

  * **Top Bar:** Right pill `حماية ورعاية مستمرة` and left step counter `الخطوة ٣ من ٣`.

  * **Hero Illustration:** Shielded smartphone displaying medical cross, ECG pulse wave, location pin, and badge `استجابة فورية`.

  * **Feature Tiles & CTA:** 2 mini cards (`تنبيه فوري — إشعار الأبناء بلمسة` and `موقعك آمن — مشاركة دقيقة ومحمية...`), pagination dots (3rd dot active gold `#F0BF56`), and full-width navy CTA `ابدأ الآن` with gold right edge and `←` button (navigates to **Page 20** Sign In or **Page 19** Role Selection).

### Page 22 — Onboarding Step 2 of 3: Family Connection (`أهلك دايمًا معاك`)

* **Viewport:** `390 × 780.5 px` | **Module:** Onboarding Walkthrough (Step 2)

* **Purpose:** Second onboarding screen introducing real-time family and caregiver synchronization.

* **UI Components & Flow:**

  * **Top Bar:** Right arrow button `→` (back to **Page 23**) and left `تخطي` (Skip to **Page 20**).

  * **Hero Illustration:** Smiling elderly user connected to family avatars on a smartphone with green status badge `• مترابطون الآن`.

  * **Copy & CTA:** Title `أهلك دايمًا معاك`, warm cream badge `خصوصية وأمان تام لك ولعائلتك`, pagination indicator (middle dot active gold `#F0BF56`), and primary navy CTA `التالي ←` (navigates to **Page 21**).

### Page 23 — Onboarding Step 1 of 3: Medication Reminders (`أدويتك في مواعيدها`)

* **Viewport:** `390 × 812 px` | **Module:** Onboarding Walkthrough (Step 1)

* **Purpose:** First onboarding screen introducing smart daily medication reminders.

* **UI Components & Flow:**

  * **Top Bar:** Right badge `تطبيق سَنَد` and left `تخطي` (Skip to **Page 20**).

  * **Hero Illustration:** Friendly patient illustration with pill bottle, notification bells, and floating card `جرعة الصباح — ٠٨:٠٠ ص`.

  * **Copy & CTA:** Title `أدويتك في مواعيدها`, subtitle explaining how SANAD reminds users of daily doses with comfort and peace of mind, pagination indicator (1st RTL dot active gold `#F0BF56`), and primary navy CTA `التالي ←` (navigates to **Page 22**).

### Page 24 — Launch Splash Screen (`سَنَد — معك في كل خطوة`)

* **Viewport:** `390 × 780 px` | **Module:** App Launch / Splash

* **Purpose:** Brand entry screen displayed upon opening the application.

* **UI Components & Flow:**

  * **Elements:** Top trust pill `رعاية صحية موثوقة لكبار السن`, elevated white square app icon with the blue-and-gold heart/caregiver/medical-cross emblem, bold `سَنَد` wordmark, subtitle `مَعَك في كل خطوة`, system descriptor `نظام المتابعة الطبية والتنبيه الذكي`, 3 gold loading dots, and footer `بأمان وراحة بال لجميع أفراد الأسرة`. Automatically transitions to **Page 23** (first-time user) or **Page 20 / 17** (returning user).

### Page 25 — Linked Care Person Details (`تفاصيل الشخص المرتبط`)

* **Viewport:** `406 × 1469 px` | **Module:** Care Circle & Permissions

* **Purpose:** Inspects and manages the connection, contact details, and data-access permissions of a linked doctor or family caregiver.

* **UI Components & Flow:**

  * **Role Switcher Tabs:** Segmented control toggling between `الطبيب المعالج` (Attending Doctor — active `#00254E`) and `المرافق العائلي` (Family Caregiver).

  * **Doctor Profile Card:** Top `#2060A3` accent border, verified avatar of `د. أحمد محمد الشمري`, badges `طبيب معتمد` and `معرّف: SND-DOC-4410`, status pill `• مرتبط بحسابك ونشط الآن`, and side-by-side buttons `اتصال مباشر` (`#00254E`) and `إرسال رسالة` (navigates to **Page 31**).

  * **Contact & Permissions (`معلومات الاتصال والصفة`):** Phone (`+966 55 123 4567`), Email (`dr.ahmed@sanadcare.sa`), Specialty & Facility (`استشاري أمراض الباطنة والقلب — مستشفى الملك فهد التخصصي - عيادة كبار السن`), and Granted Permissions (`صلاحيات الوصول الممنوحة`: receiving medication alerts, monitoring daily blood pressure and glucose readings, and receiving instant SOS alerts).

  * **Connection Management (`إدارة الاتصال بالحساب`):** Warm cream verification timestamp (`آخر تفاعل مع ملفك الصحي: اليوم ٠٩:٣٠ ص`) and soft rose destructive CTA `إلغاء ربط الحساب` (`#FFDAD6`).

### Page 26 — Add Care Circle Member Directory (`إضافة شخص`)

* **Viewport:** `430 × 1253.5 px` | **Module:** Care Circle & Directory

* **Purpose:** Search and connect with verified doctors, caregivers, and pharmacies by name, ID, or QR code.

* **UI Components & Flow:**

  * **Search & QR Banner:** Search input `ابحث بالاسم أو رقم ID`, prominent soft blue banner `مسح رمز QR — سريع وسهل` (`وجّه الكاميرا لرمز الطبيب أو الصيدلية للربط الفوري` -> navigates to **Page 30**), and category filter pills (`الكل` active `#2060A3`, `الأطباء`, `المرافقون`, `الصيدليات`).

  * **Directory Result Cards:**

    1. **Doctor:** `د. طارق المنصور` (`طبيب موثق`, `طبيب قلب وأوعية دموية`, `DOC-10245`) with navy CTA `إرسال طلب اتصال`.

    2. **Caregiver:** `أحمد السالم` (`مرافق`, `مرافق رعاية صحية`, `CG-20451`) with navy CTA `إرسال طلب اتصال`.

    3. **Pharmacy:** `صيدلية الشفاء الحديثة` (`صيدلية معتمدة`, `حي العليا، الرياض`, `PH-30120`) with blue CTA `إرسال طلب ربط`.

### Page 27 — Medication Details & Inventory Management (`تفاصيل الدواء`)

* **Viewport:** `406 × 2193 px` | **Module:** Medication Management

* **Purpose:** Complete clinical profile, daily reminder toggles, medical advice, home stock counter, and management controls for an individual medication.

* **UI Components & Flow:**

  * **Top Bar:** Back arrow, title `تفاصيل الدواء`, and left `✎ تعديل` button.

  * **Medication Hero Card:** Status pills `• نشط • التنبيهات مفعلة` and amber `علاج مزمن`, title `كونكور (Concor)` (`بيسوبرولول - Bisoprolol Fumarate`), tags `5 ملجم` & `أقراص مغلفة`, next dose box `الجرعة القادمة المجدولة: اليوم، 08:00 مساءً`, and navy button `✓ سجل التناول`.

  * **Dosage & Schedule (`تفاصيل الجرعة والاستخدام`):** Warm cream family sync notice, Dose quantity (`قرص واحد (1) — 5 ملجم`), Frequency (`مرتان يومياً — صباحاً ومساءً`), Meal instructions (`بعد الأكل بنصف ساعة مع كوب ماء وفير`), Supervising Doctor (`د. أحمد المنصوري — استشاري أمراض القلب والشرايين` with direct call icon and start date `15 يناير 2025 (مستمر)`).

  * **Daily Reminder Toggles (`مواعيد التذكير اليومية`):** `+ إضافة موعد` button, `08:00 صباحاً` (`✓ تم التناول` green badge, toggle ON), and `08:00 مساءً` (`الموعد القادم` amber badge, toggle ON, right gold accent bar).

  * **Medical Tip & Home Stock Counter:** `نصيحة الفريق الطبي` card with link `اقرأ النشرة الدوائية المبسطة`, Home inventory card (`مخزون الدواء المتبقي في المنزل: يكفي لمدة 18 يوماً (36 قرصاً)`) with `طلب إعادة صرف` (Request Refill) button.

  * **3 Management Action Buttons (`إجراءات إدارة الدواء`):**

    1. `#123B6D` Blue CTA: `✎ تعديل بيانات وجرعات الدواء`

    2. `#FFDEA1` Amber CTA: `⏸ إيقاف الدواء مؤقتاً`

    3. `#FFDAD6` Soft Rose CTA: `🗑 حذف الدواء من قائمتي`

### Page 28 — Add New Medication Form (`إضافة دواء جديد`)

* **Viewport:** `406 × 2283 px` | **Module:** Medication Management

* **Purpose:** Structured manual entry form for adding a new medication and configuring its reminder schedule.

* **UI Components & Flow:**

  * **Basic Information (`معلومات الدواء الأساسية`):** Medication Name (`بنادول إكسترا`), Concentration/Strength (`500 ملجم`), and 3x2 Dosage Form grid (`شكل الدواء`: `أقراص` selected in `#00254E`, `كبسولات`, `شراب`, `حقن`, `قطرات`, `أخرى`).

  * **Dosage & Reminder Schedule (`الجرعة ومواعيد التذكير`):** Stepper counter (`+` \[`#00254E`\] / `1 قرص` / `-`), Frequency dropdown (`مرتان يومياً (صباحاً ومساءً)`), Daily reminder slots (`08:00 ص — الجرعة الصباحية الأولى` and `08:00 م — الجرعة المسائية الثانية` with delete icons), `+ إضافة موعد تذكير آخر` button, and 2x2 Meal Timing grid (`بعد الأكل` selected in `#00254E`, `قبل الأكل`, `مع الوجبة`, `حسب إرشادات الطبيب`).

  * **Treatment Duration & Notes (`مدة العلاج وملاحظات`):** Start Date (`اليوم - 24 أكتوبر 2025`), `علاج مستمر (دائم)` toggle ON, optional notes textarea, warm cream medical accuracy notice (`تنبيه طبي موثوق`), and primary navy CTA `✓ حفظ الدواء وجدولة التذكيرات` (returns to **Page 16**).

### Page 29 — Healthcare Messages Inbox (`رسائل الرعاية الصحية — التواصل`)

* **Viewport:** `406 × 1045 px` | **Module:** Care Circle Communication

* **Purpose:** Encrypted messaging inbox connecting the elderly patient directly with their doctor, family caregiver, and pharmacy.

* **UI Components & Flow:**

  * **Header & Search:** Subtitle `سند للرعاية`, title `رسائل الرعاية الصحية`, section header `التواصل` with `دائرة موثوقة` badge, search input `ابحث في جهات الرعاية...`, and warm cream banner `رعاية نشطة ومستمرة`.

  * **3 Conversation Thread Cards:**

    1. **Doctor (Blue right bar `#2060A3`):** `د. أحمد محمد` (`طبيبك` badge, `09:38 ص`, unread count `1`): `"اتفضل، قولّي سؤالك."` -> opens **Page 31**.

    2. **Caregiver (Gold right bar `#F0BF56`):** `محمد أحمد` (`المرافق` badge, `أمس`, double-check read icon): `"متنساش ميعاد الدواء."`

    3. **Pharmacy (Slate right bar):** `صيدلية الشفاء...` (`الأربعاء`): `"تم تجهيز عبوة علاج الضغط للشحن..."`

  * **Footer & SOS FAB:** Encrypted communication reassurance card with `هل تحتاج لمساعدة في التواصل؟` button and floating crimson `*` SOS button (`#DC2626`) at bottom right.

### Page 30 — Smart QR Code Scanner (`مسح رمز Qr`)

* **Viewport:** `406 × 1423 px` | **Module:** Care Circle Linking

* **Purpose:** Camera viewfinder that scans a doctor's, caregiver's, or pharmacy's QR code for instant verified linking.

* **UI Components & Flow:**

  * **Dark Navy Camera Viewport (`#00254E`):** Top pills `• الكاميرا جاهزة للالتقاط` (green dot) and `تشغيل الكشاف` (Flashlight toggle), central QR target frame with gold corner brackets and horizontal gold laser scan line.

  * **Interactive Preview States (`حالات المسح المتاحة للتجربة`):** 3 state tabs (`طبيب جديد` active in `#00254E`, `متصل سابقاً`, `طلب معلق`).

  * **Matched Doctor Preview Card (Gold right accent bar):** Displays `د. طارق المنصور` (`طبيب معتمد`, `استشاري أمراض القلب والأوعية الدموية`, `رقم الترخيص: DOC-10245`), verification banner (`تم التحقق من بيانات الطبيب واعتماده ضمن شبكة سند الطبية`), prompt `هل تريد إرسال طلب اتصال لمشاركة ملفك الصحي؟`, and primary navy CTA `إرسال طلب اتصال`.

  * **Troubleshooting Card (`تواجه صعوبة في القراءة؟`):** Tips on cleaning the lens, holding the phone 15–20 cm away, or enabling camera permissions (`إعدادات إذن الكاميرا بالهاتف`).

### Page 31 — Direct Doctor / Caregiver Chat (`رسائل الرعاية الصحية — محادثة د. أحمد`)

* **Viewport:** `414 × 1017.5 px` | **Module:** Care Circle Communication

* **Purpose:** Real-time direct chat between the elderly patient and `د. أحمد محمد`, featuring 1-tap quick-reply chips and an instant SOS button.

* **UI Components & Flow:**

  * **Chat Sub-Header:** Doctor avatar with green online dot, name `د. أحمد ✓`, blue voice call icon, and crimson pill `طوارئ SOS` (`#BA1A1A` -> **Page 6 / Page 5**).

  * **Message Bubbles (`اليوم`):**

    * Incoming white bubble (`09:30 ص` — `د. أحمد محمد`): `"أهلاً يا أستاذ أحمد، عامل إيه النهارده؟ طمني على قياس الضغط."`

    * Outgoing `#123B6D` navy bubble (`09:35 ص ✓✓` — `أنت`): `"الحمد لله يا دكتور، عندي سؤال بخصوص ميعاد الدواء بعد الغداء."`

    * Incoming white bubble (`09:38 ص` — `د. أحمد محمد`): `"اتفضل، قولّي سؤالك. صحتك أهم حاجة."`

  * **1-Tap Elderly Quick Replies (`ردود سريعة بلمسة واحدة`):** Horizontal scrollable chips: `سؤال عن الجرعة 💊`, `تأكيد الموعد 🩺`, `أنا بخير والحمد لله`.

  * **Input Bar:** Camera attachment button, voice note mic button, text input `اكتب رسالتك هنا...`, and `#00254E` navy send button.

### Page 32 — AI Prescription OCR Review & Verification (`مراجعة بيانات الروشتة`)

* **Viewport:** `406 × 2568.2 px` | **Module:** AI Prescription Scanner (`قراءة الروشتة`)

* **Purpose:** Human-in-the-loop verification screen after taking a photo of a paper prescription, allowing the patient or caregiver to review AI-extracted medicines and resolve illegible handwriting before scheduling reminders.

* **UI Components & Flow:**

  * **Scanned Prescription Summary Card:** Thumbnail of the paper prescription labeled `ممسوحة`, badge `✓ تم التحليل بواسطة سند الذكي`, title `روشتة د. أحمد المنصوري` (`تاريخ الالتقاط: اليوم، 10:30 ص`), `عرض الروشتة` zoom button, and re-scan icon.

  * **Verification Warning Banner:** Warm gold card `تنبيه المراجعة والتدقيق` noting that SANAD never activates a dosage without user confirmation.

  * **Extracted Medication 1 (`الدواء الأول: كونكور — Concor 5mg`):** Leading right `#00254E` navy bar, blue badge `جاهز للتأكيد`, pre-filled name `كونكور (Concor 5mg)`, concentration `5 ملجم`, form `أقراص`, dose `قرص واحد يومياً — 08:00 صباحاً`, meal timing `✓ بعد الأكل` selected in `#00254E`, chronic toggle `علاج مستمر (دائم)` ON, and clinical notes.

  * **Extracted Medication 2 — Ambiguity Resolution (`الدواء الثاني: ميتفورمين — Metformin (منظم السكر)`):** Leading right `#F0BF56` gold bar, dark amber badge `⚠ يحتاج إكمال`, AI handwriting warning (`لم يتعرف الذكاء الاصطناعي على تركيز هذا الدواء لوجود تشويش بخط الطبيب`), required concentration field `تركيز الدواء المطلوبة * مطلوب إدخاله`, quick-tap concentration chips (`500ملجم`, `850 ملجم`, `1000ملجم`), frequency `مرتان يومياً`, first dose `09:00 ص`, plus `تعديل التفاصيل المتقدمة` and red `حذف الدواء من القائمة` actions.

  * **Bottom Actions:** `+ إضافة دواء آخر من نفس الروشتة`, family sync card (`مشاركة مع المرافق`), primary navy CTA `✓ تأكيد وإضافة الدواء لجدولي` (navigates to **Page 16**), and `إلغاء والعودة للكاميرا`.

### Page 33 — Doctor Account Registration (`إنشاء حساب الطبيب`)

* **Viewport:** `406 × 2126 px` | **Module:** Authentication & Registration (Doctor Role)

* **Purpose:** Professional onboarding and credential verification form when a user selects `طبيب أو ممارس صحي` on **Page 19**.

* **UI Components & Flow:**

  * **Header:** Badge `الانضمام إلى الكادر الطبي`, title `إنشاء حساب الطبيب`.

  * **Personal Data (`البيانات الشخصية`):** Full Name (`د. أحمد مصطفى الهاشمي`), Age (`36 سنة`), Gender (`♂ ذكر` selected in `#00254E` vs `♀ أنثى`).

  * **Professional Details (`المعلومات المهنية`):** Medical Specialty dropdown (`أمراض الباطنة والمسنين`) and University / Graduation Institution (`جامعة القاهرة - كلية طب قصر العيني`).

  * **Academic Qualification Proof (`إثبات المؤهل العلمي — إلزامي للتحقق`):** Uploaded file card `شهادة_التخرج_الكلية_البكالوريوس....` (`1.8 ميجابايت • قيد التدقيق`) with refresh/delete icons, and upload dropzone `+ رفع وثيقة إضافية أو ترخيص` (`PDF, JPG, PNG — الحد الأقصى: 10 ميجابايت`).

  * **Contact & Security (`بيانات الاتصال والأمان`):** Phone/Email toggle, Mobile number (`🇪🇬 +20 011 9876 5432`), Password (`DoctorSanad#2024`), Confirm Password.

  * **Medical Accreditation Notice & Submit:** Warm cream card (`مراجعة أمنية واعتماد طبي` explaining Syndicate license verification by SANAD's medical team), primary navy CTA `إرسال طلب التسجيل ←`, and login link `لديك حساب بالفعل؟ تسجيل الدخول` (-> **Page 20**).

### Page 34 — Doctor Portal: Patient Clinical Profile (`Doctor Patients — ملف المريض: أحمد محمود`)

* **Viewport:** `426 × 1768 px` | **Module:** Doctor Clinical Portal (`سَنَد الطبيب`)

* **Purpose:** Detailed clinical view of a linked elderly patient (`أحمد محمود`), showing caregiver sync status, elevated blood pressure alerts, medical history, files, and physician quick notes.

* **UI Components & Flow:**

  * **Family Sync Banner:** Warm gold banner `متابعة عائلية متصلة — آخر تحديث من المرافق: اليوم 09:45 ص` with dark pill `نشط`.

  * **Patient Identity Card:** Avatar of `أحمد محمود` (`68 سنة • ذكر • PAT-20481`), blue badge `مريض مرتبط`, amber warning pill `⚠ يحتاج متابعة دورية`, and caregiver badge `المرافق: د. طارق (الابن)`.

  * **Communication Row:** `اتصال مباشر` (White card) and `محادثة المريض` (Solid `#123B6D` navy CTA -> opens chat).

  * **Latest Clinical Measurements (`آخر القياسات السريرية — منذ ساعتين`):** Card with leading right gold warning bar (`#F0BF56`), timestamp `22 نوفمبر 2026 — 09:30 ص`, badge `جهاز معتمد`, **Blood Pressure `150/95 mmHg`** flagged with amber warning `• أعلى من المستهدف الروتيني`, and **Pulse `82 ن/دقيقة`** marked `• ضمن النطاق الطبيعي`.

  * **2x2 Health Status Summary (`ملخص الحالة الصحية`):** `الحالة المزمنة: ارتفاع ضغط الدم (تشخيص منذ 2018)`, `التخصص المتابع: قلب وأوعية دموية`, `آخر مراجعة: 20 نوفمبر 2026`, `الخطة العلاجية: تحت المتابعة (مستقرة عموماً)`.

  * **Medical Files & Plans (`المعلومات والملفات الطبية`):**

    1. `السجل الطبي والتحاليل` (`3 ملفات جديدة` — blood tests, `ECHO`).

    2. `خطة الأدوية والجرعات` (amber pill `أملوديبين 5mg`).

    3. `جدول المواعيد والزيارات` (soft blue pill `القادم: 28 نوفمبر`).

  * **Doctor's Quick Clinical Note (`ملاحظة الطبيب السريعة`):** Editable clinical note recommending low sodium intake and daily morning BP checks, noting that if BP exceeds `140/90` for 3 consecutive days, the ARB dosage (`مثبطات مستقبلات الأنجيوتنسين`) will be increased. Includes floating chat FAB (`4`) and 4-tab Doctor Bottom Navigation Bar (`المرضى` active).

### Page 35 — Doctor Portal: My Patients Directory (`سَنَد الطبيب — مرضاي`)

* **Viewport:** `426 × 1066 px` | **Module:** Doctor Clinical Portal (`المرضى` Tab)

* **Purpose:** Searchable, filterable roster of all elderly patients linked to the doctor's digital clinic (`24 مريضاً مرتبطاً`).

* **UI Components & Flow:**

  * **Header & Search:** `سَنَد الطبيب — عيادة القلب الرقمية`, title `مرضاي` with `24 مريضاً مرتبطاً` soft blue badge, search input `ابحث عن مريض بالاسم أو رقم التعريف`, and filter pills (`الكل` active `#00254E`, `يحتاج متابعة`, `مستقر`).

  * **4 Patient Cards (Color-Coded Right Status Bars):**

    1. **`أحمد محمود` (`#SND-1042`):** `68 سنة • ذكر`, gold right bar (`#F0BF56`), amber badge `• يحتاج متابعة` -> taps into **Page 34**.

    2. **`منى إبراهيم` (`#SND-1089`):** `72 سنة • أنثى`, blue right bar (`#2060A3`), soft blue badge `• مستقر` (`آخر متابعة: 20 أكتوبر`).

    3. **`محمد علي` (`#SND-1104`):** `65 سنة • ذكر`, monogram avatar `م ع`, blue right bar (`#2060A3`), soft blue badge `• مستقر` (`آخر متابعة: 18 أكتوبر`).

    4. **`فاطمة حسن` (`#SND-1127`):** `70 سنة • أنثى`, gold right bar (`#F0BF56`), amber badge `• يحتاج متابعة`.

### Page 36 — Doctor Portal: Appointments Calendar (`سَنَد الطبيب — المواعيد`)

* **Viewport:** `426 × 1565.8 px` | **Module:** Doctor Clinical Portal (`المواعيد` Tab)

* **Purpose:** Clinical appointment scheduler and daily visit tracker for the physician.

* **UI Components & Flow:**

  * **3 KPI Summary Cards:** `5 اليوم` (Today — top blue bar), `8 القادمة` (Upcoming — top gold bar), `12 مكتملة` (Completed — top dark navy bar).

  * **Weekly Calendar Strip (`أكتوبر 2024`):** Horizontal day picker (`السبت 20` through `الجمعة 26`) with `الأربعاء 24` highlighted in `#123B6D` navy and indicator dots below days.

  * **Filter Pills:** `الكل (5)` (active `#00254E`), `القادمة (3)`, `مكتملة (2)`, `ملغاة (0)`.

  * **Today's Appointments List (`مواعيد اليوم — 3 متبقية — الأربعاء، 24 أكتوبر`):**

    1. **`أحمد محمود (68 سنة)`:** Gold right accent bar, `متابعة دورية — اعتلال عضلة القلب`, `10:00 ص`, amber alert pill `🔔 قادم بعد 20 دقيقة`, phone call button, and primary navy CTA `عرض التفاصيل` (-> **Page 34**).

    2. **`منى إبراهيم (72 سنة)`:** Blue right accent bar, `استشارة طبية — تخطيط القلب`, `11:30 ص`, companion tag `برفقة الابن (خالد)`, call button, and `عرض التفاصيل`.

    3. **`محمد علي (65 سنة)`:** Blue right accent bar, `متابعة قياسات الضغط وتعديل الجرعة`, `01:00 م`, location tag `حضور في العيادة (غرفة 3)`, call button, and `عرض التفاصيل`.

  * **Tomorrow Preview Card:** `غداً (الخميس 25 أكتوبر) — 2 موعدان مجدولان للفحص المبكر`.

### Page 37 — Doctor Portal: Home Dashboard (`سَنَد الطبيب — مرحباً، د. أحمد`)

* **Viewport:** `426 × 1780 px` | **Module:** Doctor Clinical Portal (`الرئيسية` Tab)

* **Purpose:** Physician's daily command center combining patient KPIs, clinical vital alerts, and today's session queue.

* **UI Components & Flow:**

  * **Welcome Card:** `مرحباً، د. أحمد ✓`, amber specialty badge `طبيب قلب وأوعية دموية`, date chip `الأربعاء، ٢٤ أكتوبر`, and subtitle `إليك ملخص متابعة مرضاك اليوم`.

  * **3 KPI Metric Cards:** `٢٤ مرضاي` (Blue icon), `٥ مواعيد اليوم` (Navy icon), `٣ تنبيهات مهمة` (Gold ECG icon).

  * **Quick Navigation Switcher:** `قائمة المرضى` (Solid `#00254E` navy button -> **Page 35**) and `المواعيد` (White button -> **Page 36**).

  * **Clinical Alerts Feed (`تنبيهات المرضى — ٣ تنبيهات سريرية`):**

    1. **`أحمد محمود (٦٨ سنة)` (Gold right bar `#F0BF56`):** `قراءة ضغط الدم الأخيرة أعلى من النطاق المحدد لمتابعته` with amber CTA `مراجعة السجل` (-> **Page 34**).

    2. **`منى إبراهيم (٧٢ سنة)` (Blue right bar `#2060A3`):** `لم يتم تسجيل قياس ضغط الدم اليوم` with soft blue CTA `إرسال تذكير`.

    3. **`محمد علي (٦٥ سنة)` (Navy right bar `#00254E`):** `موعد المتابعة الدورية مستحق` with soft blue CTA `تأكيد الموعد`.

  * **Today's Appointments Queue (`مواعيد اليوم — عرض الكل >`):**

    1. **`أحمد محمود` (`١٠:٠٠ ص — قادم`):** Tag `فحص سريري`, call button, and primary navy CTA `بدء الجلسة`.

    2. **`منى إبراهيم` (`١١:٣٠ ص — مؤكد`):** Tag `تخطيط القلب`, clipboard button, and `التفاصيل`.

    3. **`محمد علي` (`٠١:٠٠ م — مؤكد`):** Tag `مراجعة القياسات`, clipboard button, and `التفاصيل`.

  * **Bottom Navigation:** Floating chat button (`٤`) and 4-tab Doctor Bottom Navigation Bar (`الرئيسية` active).

# الجزء 2 (الشاشات التكميلية العشر 38..47 وبوابات المرافق والويب والبلوتوث واستبيان SUS): مواصفات شاشات تطبيق المرافق، شاشة إقران البلوتوث (`BLE GATT`)، وبوابات الويب، وبروتوكول قابلية الاستخدام (`SANAD Caregiver Screens, BLE Pairing, Web Portals & SUS Protocol`)

**اسم النظام:** سَنَد — معك في كل خطوة (`SANAD Smart Healthcare & Emergency Response System v2.5.0-Audited`)  
**الغرض من الملف:** التوثيق الكامل للشاشات العشر التكميلية (**شاشات 38 إلى 47** — ليصبح إجمالي المنظومة **47 شاشة موثقة بالكامل**)، شاملاً **الشاشات الـ 4 المخصصة لتطبيق المرافق العائلي والممرض (`Caregiver Portal`)**، و**شاشة إقران وقراءة أجهزة البلوتوث الطبية (`BLE GATT IEEE-11073 Parser`)**، و**بوابتي الويب للإدارة والصيدلية (`sanad_web_portals`)**.

## 1. شاشات ورحلة تطبيق المرافق العائلي والممرض (`Caregiver Portal — Screens 43, 44, 45`)

عندما يسجل **المرافق العائلي (`أحد أفراد الأسرة`)** أو **الممرض (`ممرض أو مقدم رعاية`)** دخوله من شاشة 20 (بعد التسجيل من شاشة 1)، لا يدخل إلى شاشة فارغة؛ بل يفتح له **وضع المرافق المتكامل** الذي يضم الشاشات التالية:

### 1.1 شاشة 43: اللوحة الرئيسية للمرافق ومبدّل المرضى (`Caregiver Home & Multi-Patient Switcher — /caregiver/home`)
* **الشريط العلوي (`CaregiverPatientSwitcherBar`):**
  * يعرض بطاقة المريض النشط حالياً: صورة `عم أحمد المنشاوي (72 سنة • SND-84920)` + حالة الاتصال اللحظية:
    * نقطة خضراء (`#10B981`): **`متصل الآن • آخر مزامنة منذ دقيقتين`**.
    * أو شارة كهرمانية (`#FFDEA1`): **`هاتف والدك غير متصل بالإنترنت منذ 40 دقيقة (يعمل بالوضع المحلي)`**.
  * قائمة منسدلة **`▼ تبديل المريض`** تتيح للابن (الذي يتابع والده ووالدته) أو الممرض التبديل بلمسة واحدة بين المرضى المرتبطين بحسابه (`عم أحمد المنشاوي` $\leftrightarrow$ `الحاجة فاطمة حسن`) مع زر **`+ ربط مسن جديد عبر QR`**.
* **بطاقة ملخص الاطمئنان السريع (`Today's Care Snapshot`):**
  * **حلقة التزام الأدوية اليوم (`Adherence Ring`):** `٢ من ٤ جرعات مكتملة (٥٠٪)`، مع موعد الجرعة القادمة (`باراسيتامول 500 مجم — 10:00 ص`) وزر **`تأكيد أنه تناولها هاتفياً`** أو **`إضافة / تعديل دواء عن بُعد`** (يفتح شاشة 28 أو شاشة 32 لتصوير روشتة الوالد من هاتف الابن!).
  * **شبكة آخر القياسات الحيوية للوالد:** تعرض آخر قراءة ضغط (`120/80 مثالي` أو `150/95 يحتاج متابعة`) والنبض والأكسجين والسكر مع زر **`عرض السجل الصحي الكامل وتصدير PDF`** (يفتح شاشة 15 بصلاحية المرافق).
  * **شريط التواصل والطوارئ السريع:** زر **`اتصال صوتي مباشر بوالدك`** + زر **`محادثة الطبيب المعالج (د. أحمد الهاشمي)`**.

### 1.2 شاشة 44: خريطة تتبع الطوارئ الحية للمرافق (`Caregiver Live SOS Tracking Map — /caregiver/sos-live-map/:incident_id`)
* **متى تفتح؟** تفتح تلقائياً فوق شاشة قفل هاتف المرافق عبر **`CallKit / Critical Alert`** بصوت صافرة عالية يتجاوز وضع الصامت فور ضغط المسن على زر **`SOS`** (المستوى الأول أو الثالث — شاشة 3 و4).
* **المكونات والتفاعل:**
  * شريط علوي أحمر نابض (`#BA1A1A`): **`🚨 استغاثة طوارئ نشطة من: عم أحمد المنشاوي (المستوى الأول: تم طلب الإسعاف 123)`**.
  * **خريطة تفاعلية حية (`Live GPS Breadcrumb Map`):** تعرض دبوس موقع الوالد المتحرك لحظياً عبر حدث `sos:location_update`، مع بطاقة العنوان المؤكد: **`شارع 9، المعادي، القاهرة`** ونوع المصدر (`إحداثيات GPS حية دقة 4م` أو `آخر موقع معروف قبل دخول المصعد`).
  * **3 أزرار إجراء فوري بعرض الشاشة:**
    1. زر أخضر: **`📞 رد / اتصال صوتي فوري بوالدك (LiveKit / GSM)`**.
    2. زر أزرق: **`🗺️ فتح الاتجاهات في خرائط جوجل للوصول إليه فوراً`**.
    3. زر كحلي: **`✓ تأكيد الوصول وإنهاء حالة الطوارئ`**.

### 1.3 شاشة 45: شاشة تصعيد الجرعة الفائتة الذكية (`Caregiver Missed-Dose Escalation Screen — /caregiver/missed-dose-alert/:dose_log_id`)
* **متى تفتح؟** عندما تنتهي فترة السماح الفعالة (`effective_grace_deadline_utc = scheduled_time + 30m + snooze_extensions`) دون تأكيد الجرعة.
* **التمييز الذكي لمنع الهلع الكاذب (`Online vs. Offline Patient Distinction`):**
  * **الحالة أ (هاتف المريض متصل بالإنترنت ولم يؤكد الجرعة):**
    * تعرض شارة كهرمانية/حمراء: **`⚠️ جرعة فائتة: لم يؤكد والدك تناول جرعة (كونكور 5 ملجم — 08:00 صباحاً)`**.
  * **الحالة ب (هاتف المريض غير متصل بالإنترنت وقت حلول الجرعة):**
    * تعرض شارة زرقاء هادئة: **`ℹ️ هاتف والدك غير متصل بالإنترنت منذ 07:30 ص — قد يكون تناول جرعة (كونكور 5 ملجم) وسجلها محلياً على هاتفه.`**.
* **أزرار الإجراء للمرافق:**
  1. **`📞 اتصال بوالدك للاطمئنان وتذكيره`**.
  2. **`💬 إرسال رسالة تذكير سريعة ("متنساش ميعاد الدواء")`** (كما ظهرت في شاشة 29).
  3. **`✓ تأكيد نيابة عن والدي (أخبرني هاتفياً أنه تناولها)`** (يرسل `confirmed_via = 'CAREGIVER_REMOTE'` بنفس `idempotency_key` فلا يُخصم القرص مرتين عند عودة إنترنت الوالد!).

## 2. شاشة إقران وقراءة أجهزة البلوتوث الطبية (`Screen 46: BLE GATT Medical Device Pairing & IEEE-11073 Parser`)

* **المسار:** `/patient/vitals/ble-pairing` (تفتح من زر **`+ إضافة -> قراءة من جهاز معتمد`** في شاشة 15 أو من شاشة 14).
* **التصميم:** رادار بحث بلوتوث مبسط يعرض الأجهزة الطبية القريبة المعتمدة (`جهاز ضغط Omron HEM-7155T`، `جهاز أكسجين Beurer PO 60`، `جهاز سكر Accu-Chek Guide`، أو `ربط الساعة الذكية عبر Health Connect / Apple Health`).
* **المواصفة البرمجية لتحليل بايتات `IEEE-11073 16-bit SFLOAT` وتحويل الوحدات (`ble_gatt_medical_service.dart`):**
  1. **فك تشفير `SFLOAT (16-bit)` في خصائص `0x2A35` (الضغط) و`0x2A18` (السكر):**
     * يتكون الرقم من `4-bit signed exponent (base 10)` في البتات العليا و`12-bit signed mantissa` في البتات السفلى: $\text{value} = \text{mantissa} \times 10^{\text{exponent}}$.
  2. **تحويل الوحدات التلقائي إلى الوحدات القياسية المصرية (`Unit Normalization`):**
     * **في خدمة ضغط الدم (`0x1810 -> 0x2A35`):** يفحص البت رقم `0` من بايت الأعلام (`Flags Byte`):
       * إذا كان `0` $\implies$ القراءة بوحدة `mmHg` جاهزة (`120/80`).
       * إذا كان `1` $\implies$ القراءة بوحدة `kPa`، فيحولها فوراً إلى `mmHg` بالمعادلة: $\text{mmHg} = \text{round}(\text{kPa} \times 7.50062)$.
     * **في خدمة سكر الدم (`0x1808 -> 0x2A18`):** يفحص بت الوحدة في `Flags`:
       * إذا كانت بوحدة `mol/L` (`mmol/L`)، يحولها فوراً إلى `mg/dL` المعتمدة في مصر بالمعادلة: $\text{mg/dL} = \text{round}(\text{mmol/L} \times 18.0182)$.

## 3. تصميم وتدفق بوابتي الويب للإدارة والصيدلية (`Screens 41 & 47 — sanad_web_portals`)

### 3.1 شاشة 41: لوحة ويب الإدارة لاعتماد الأطباء والصيدليات (`portal.sanadcare.eg/admin`)
* **آلية المصادقة المشددة:** تسجيل دخول ببريد الأدمن + كلمة المرور + **كود مصادقة ثنائية `TOTP 2FA` متغير كل 30 ثانية**.
* **تدفق العمل (`Admin Verification Workflow`):**
  1. يختار المراجع الطبي طلباً من قائمة **`طلبات الأطباء قيد التدقيق (PENDING_AUDIT)`** (القادمة من شاشة 33).
  2. يعرض النصف الأيمن من الشاشة بيانات الطبيب (`د. أحمد مصطفى الهاشمي`، `أمراض الباطنة والمسنين`، `جامعة القاهرة - كلية طب قصر العيني`)، ويعرض النصف الأيسر عارض `PDF/Image` لوثيقة `شهادة_التخرج_البكالوريوس.pdf` المجلوبة برابط `S3 Presigned URL` صالح لـ 5 دقائق.
  3. يدخل المراجع رقم قيد النقابة الموثق من الوثيقة ويضغط **`✓ اعتماد وتفعيل الحساب`** (فيرسل النظام إشعار `FCM` ورسالة ترحيب للطبيب وتفتح له بوابة `سَنَد الطبيب` — شاشة 37)، أو يضغط **`✕ رفض مع طلب إعادة رفع وثيقة أوضح`** (فيظهر السبب للطبيب في شاشة 42).

### 3.2 شاشة 47: بوابة ويب الصيدلية المعتمدة (`portal.sanadcare.eg/pharmacy`)
* **تدفق العمل (`Pharmacy Refill Fulfillment Workflow`):**
  1. عندما يضغط المريض أو المرافق على زر **`طلب إعادة صرف`** في شاشة 27 (`كونكور 5 ملجم`)، يظهر الطلب لحظياً في جدول **`طلبات إعادة الصرف الجديدة`** لدى `صيدلية الشفاء الحديثة (PH-30120)`.
  2. يراجع الصيدلي الدواء والتركيز واسم الطبيب الواصف (`د. أحمد المنصوري`) وعنوان توصيل المريض (`شارع 9، المعادي، القاهرة`).
  3. يضغط الصيدلي على **`تجهيز العبوة وإرسالها للشحن`**، فيحدث النظام حالة الطلب إلى `READY_FOR_DELIVERY` ويرسل الرسالة التلقائية لغرفة محادثة المريض في **شاشة 29**: *"تم تجهيز عبوة علاج الضغط للشحن..."*.

## 4. الشاشات التكميلية الأخرى (`Screens 38, 39, 40, 42`) وآلة حالة `CallKit` وبروتوكول `SUS`

* **شاشة 38 (`مركز الإشعارات — /notifications`):** تفتح من جرس الهيدر، وتعرض فلاتر (`الكل`، `الأدوية`، `القياسات والطبيب`، `الطوارئ والعائلة`) مع زر قراءة صوتية.
* **شاشة 39 (`حجز موعد للمريض — /patient/appointments/book`):** تتيح للمريض أو المرافق حجز موعد عيادة أو استشارة عن بُعد مع الطبيب المرتبط.
* **شاشة 40 (`إعدادات الطبيب — /doctor/settings`):** التبويب الرابع في بوابة الطبيب لضبط بيانات العيادة، رمز `QR` للطبيب، والطبيب المناوب البديل.
* **شاشة 42 (`شاشة انتظار الطبيب قيد التدقيق — /doctor/pending-audit`):** تظهر للطبيب بعد التسجيل من شاشة 33 حتى يتم اعتماده من لوحة الإدارة (شاشة 41)، وتتيح له إعادة رفع الوثيقة إذا رُفضت.
* **توضيح عدّاد الـ 30 ثانية واتصال الإسعاف `tel:123` (شاشة 6 -> شاشة 3):**
  * شارة `30 ث` في شاشة 6 تعني مهلة الأمان لإلغاء الضغط الخاطئ في شاشة 3؛ وخلالها يرسل السيرفر فوراً موقع المريض المؤكد (`شارع 9، المعادي، القاهرة`) ورسالة `SMS` وتنبيه `Critical Alert` للمرافق العائلي، ثم يفتح لوحة اتصال الهاتف جاهزة على الرقم `123` بلمسة واحدة مع إبقاء إشعار بارز في أعلى الشاشة يحتوي على العنوان النصي ليقرأه المسن لموظف الإسعاف.
* **بروتوكول قابلية الاستخدام لكبار السن (`SUS Questionnaire`):** يطبق الاستبيان العشري القياسي على عينة كبار السن (`60–80 سنة`) عبر المهام الخمس الأساسية بمعيار قبول مستهدف **`Target SUS >= 80.0 / 100`**.


## 5. آلة حالة مكالمات الطوارئ عبر `CallKit` و`PushKit VoIP` (`Lock-Screen Emergency Ringing State Machine`)

تضمن هذه الآلة رنين هاتف المرافق العائلي (`شاشة 44`) بصوت صافرة الطوارئ حتى لو كان الهاتف مقفولاً أو على الوضع الصامت (`Silent / Do Not Disturb`):

1. **`VOIP_PUSH_RECEIVED`:** يستقبل `AppDelegate.swift` إشعار `PushKit` عالي الأولوية من السيرفر عند ضغط المسن على `SOS`، ويستدعي متزامناً وفي نفس دالة الاستدعاء `CXProvider.reportNewIncomingCall` (لتجنب حظر iOS 17/18).
2. **`LOCK_SCREEN_RINGING`:** يعرض نظام التشغيل واجهة الاتصال الطارئ الكاملة فوق شاشة القفل باسم **`🚨 استغاثة طوارئ: عم أحمد المنشاوي`**.
3. **`RESPONDER_ANSWERED`:** فور ضغط الابن على زر الرد الأخضر، يرسل التطبيق `POST /api/v1/sos/{incident_id}/acknowledge`، ويفتح **شاشة 44 (خريطة التتبع الحية)**، وينضم لغرفة `LiveKit WebRTC` الصوتية.
4. **`TIMEOUT_ESCALATION_45S`:** إذا لم يرد المرافق الأول (`CG-20451`) خلال 45 ثانية، يصعّد عامل `Celery` الرنين تلقائياً إلى المرافق الثاني (`CG-20452`) والطبيب المناوب.

## 6. الاستبيان القياسي العشري لقابلية الاستخدام لكبار السن (`10-Item System Usability Scale — SUS Protocol`)

يُطبق استبيان `SUS` القياسي (بمقياس ليكرت من `1 = غير موافق بشدة` إلى `5 = موافق بشدة`) على عينة مكونة من **15 مسناً (60–80 سنة)** و**10 مرافقين عائليين**:

| م | البند في استبيان `SUS` المكيّف لكبار السن في سَنَد | القطبية الحسابية | متوسط الدرجة المستهدف |
| :--- | :--- | :--- | :--- |
| `1` | أعتقد أنني سأستخدم تطبيق سَنَد بانتظام لمتابعة أدويتي وصحتي | فردي (`Score - 1`) | `>= 4.5 / 5` |
| `2` | وجدت تطبيق سَنَد معقداً أكثر مما ينبغي | زوجي (`5 - Score`) | `<= 1.4 / 5` |
| `3` | وجدت قراءة الخطوط والضغط على الأزرار والميكروفون سهلاً ومريحاً | فردي (`Score - 1`) | `>= 4.6 / 5` |
| `4` | أعتقد أنني أحتاج لمساعدة شخص تقني في كل مرة أستخدم فيها التطبيق | زوجي (`5 - Score`) | `<= 1.6 / 5` |
| `5` | وجدت أن المساعد الصوتي وقارئ الروشتات وزر الطوارئ متكاملة بشكل جيد | فردي (`Score - 1`) | `>= 4.5 / 5` |
| `6` | أعتقد أن هناك تضارباً أو عدم اتساق في شاشات التطبيق | زوجي (`5 - Score`) | `<= 1.3 / 5` |
| `7` | أتصور أن معظم كبار السن سيتعلمون استخدام سَنَد بسرعة كبيرة | فردي (`Score - 1`) | `>= 4.5 / 5` |
| `8` | وجدت استخدام التطبيق مرهقاً أو مربكاً | زوجي (`5 - Score`) | `<= 1.3 / 5` |
| `9` | شعرت بالثقة والأمان أثناء استخدام زر الطوارئ وتأكيد الجرعات | فردي (`Score - 1`) | `>= 4.7 / 5` |
| `10` | احتجت لتعلم أشياء كثيرة ومعقدة قبل أن أتمكن من البدء في استخدام التطبيق | زوجي (`5 - Score`) | `<= 1.4 / 5` |

* **معادلة حساب درجة `SUS` القياسية:**
  $$\text{SUS Score} = 2.5 \times \left( \sum_{i \in \{1,3,5,7,9\}} (X_i - 1) + \sum_{j \in \{2,4,6,8,10\}} (5 - X_j) \right) \ge 80.0 / 100 \text{ (Grade A)}$$

## 7. ترقيات `v2.5.0-Audited` للشاشات المكملة (`IEEE-11073 SFLOAT`, `RACP 0x2A52`, `Web Portals 41 & 47`)
* **شاشة 46 (`BLE GATT Medical Device Pairing`):** استخدام محلل `Ieee11073Parser.parseSFloat` لاكتشاف قيم الحراسة الطبية (`0x07FF NaN`, `0x0800 NRes`) ومنع تسجيل قراءات فاسدة، مع مخاطبة `RACP (0x2A52)` لسحب القراءات المخزنة في ذاكرة جهاز الضغط أو السكر.
* **شاشة 41 (`Web Admin Verification Portal`) وشاشة 47 (`Web Pharmacy Refill Portal — PH-30120`):** إلزام تحقق `TOTP 2FA` (`amr: ["pwd", "totp"]`) لقرارات اعتماد الأطباء في شاشة 41، وتحديث مخزون الأقراص `stock_pills_remaining` تلقائياً عند تسليم الطلب (`DELIVERED`) في شاشة 47.

# الجزء 3 (توحيد البيانات المصرية ومصفوفة التتبع الشاملة للـ 47 شاشة والحالات الحدية): تقرير الفحص العميق، النوافذ الفرعية، توحيد البيانات المرجعية، ومصفوفة التتبع الكاملة للـ 47 شاشة (`SANAD Deep Audit, Unified Egypt Personas & 47-Screen Traceability Matrix v2.5.0-Audited`)

**اسم النظام:** سَنَد — معك في كل خطوة (`SANAD Smart Healthcare & Emergency Response System v2.5.0-Audited`)  
**الغرض من الملف:** توثيق التبويبات والنوافذ الفرعية، وتوحيد كافة الأسماء والأرقام والتواريخ على **البيئة المرجعية المصرية (`+20`، القاهرة، إسعاف `123`، الخط الساخن `19800`، النطاق `sanad.health`، والإصدار `v2.5.0-Audited`)**، مع **مصفوفة التتبع الكاملة للشاشات الـ 47 (`Screen -> Route -> Bloc -> Hive Box -> API Operation -> PostgreSQL Table`)** والحالات الحدية الاثنتي عشرة.

## 1. جدول توحيد البيانات المرجعية بين لقطات Figma الأولية وقاعدة بيانات الإنتاج (`Prototype-to-Production Data Normalization`)

| العنصر | ما ظهر في بعض لقطات Figma الأولية (`Mockup`) | القيمة القياسية الموحدة في الكود وقاعدة البيانات (`Production Canonical Value`) |
| :--- | :--- | :--- |
| **الدولة، كود الهاتف، والإسعاف** | خليط بين `+20` (شاشات 1، 3، 18، 33) و`+966` (شاشات 7، 8، 9، 25) | **جمهورية مصر العربية (`+20`، توقيت `Africa/Cairo`، الإسعاف الوطني `123`، الخط الساخن `19800`، النطاق `sanad.health`)** |
| **هوية المريض وعمره** | `عم أحمد المنشاوي` (72 سنة في شاشة 9/10/14) و`أحمد محمود` (68 سنة في شاشة 34/35) | **`عم أحمد بن عبد الرحمن المنشاوي`** — مواليد `15 مارس 1954` (**`72 سنة`**)، المعرف العام: **`SND-84920`**، الملف السريري لدى الطبيب: **`PAT-20481`**، الهاتف: **`+20 10 1234 5678`**، العنوان: **`شارع 9، المعادي، القاهرة`** |
| **المرافقون العائليون (الأبناء)** | `محمد أحمد` (شاشة 4/14/29)، `د. طارق المنشاوي` (شاشة 9/34)، `م. فيصل المنشاوي` (شاشة 10) | • **المرافق العائلي الأساسي (الابن الأول):** **`محمد أحمد المنشاوي`** (`CG-20451`، الهاتف `+20 10 9988 7711`).<br>• **المرافق العائلي الثاني (الابن الطبيب):** **`د. طارق أحمد المنشاوي`** (`CG-20452`، الهاتف `+20 10 5599 8877`). |
| **الأطباء المعالجون** | `د. أحمد محمد الهاشمي / الشمري` و`د. طارق المنصور` | • **طبيب الباطنة والقلب الأساسي:** **`د. أحمد محمد الهاشمي`** (`DOC-04410` — استشاري الباطنة والقلب، مستشفى قصر العيني، `dr.ahmed@sanad.health`).<br>• **استشاري القلب الثاني:** **`د. طارق المنصور`** (`DOC-10245` — استشاري أمراض القلب والأوعية الدموية). |
| **الصيدلية المعتمدة** | `صيدلية الشفاء الحديثة — حي العليا` (شاشة 26) | **`صيدلية الشفاء الحديثة`** (`PH-30120` — شارع 9، المعادي، القاهرة). |
| **جرعة دواء `كونكور 5 ملجم`** | مرتان يومياً في شاشة 27 مقابل قرص واحد صباحاً في شاشة 32 | **قرص واحد يومياً (`08:00 صباحاً بعد الإفطار`)** لدواء `كونكور 5 ملجم (Bisoprolol)`، بينما جرعة المساء (`08:00 مساءً` في شاشة 16) هي لدواء **`أملوديبين 5 ملجم (Amlodipine)`** (الظاهر في شاشة 34)، والمخزون المنزلي `36 قرصاً` يكفي لمدة `36 يوماً` لكونكور (أو `18 يوماً` لدواء يؤخذ مرتين يومياً مثل `ميتفورمين 850 ملجم`). |
| **رقم الإصدار والتواريخ** | `1.0.0` في شاشة 12 و`2.4.0` في شاشة 14 | **`الإصدار 2.5.0-Audited (`2.5.0+25`)`** (يُقرأ ديناميكياً عبر `package_info_plus`)، والتواريخ ديناميكية تُحسب من تاريخ اليوم الفعلي بتوقيت `Africa/Cairo`. |

## 2. توصيف التبويبات والحالات الفرعية والنوافذ المنبثقة (`Sub-Views, Tabs & Bottom Sheets`)

### 2.1 التبويب الثاني في شاشة 25: `المرافق العائلي` (مقابل `الطبيب المعالج`)
عند التبديل إلى تبويب **`المرافق العائلي`** في أعلى **شاشة 25 (`تفاصيل الشخص المرتبط`)**:
* يعرض بطاقة **`محمد أحمد المنشاوي`** (`مرافق عائلي معتمد ✓`، `معرّف: CG-20451`، `الابن — المسؤول الأساسي وجهة الاتصال الأولى للطوارئ`، الهاتف `+20 10 9988 7711`).
* يعرض الصلاحيات الأربع الممنوحة له (`can_view_location`, `can_edit_meds`, `can_view_vitals`, `receive_missed_dose_alerts`) مع إمكانية تعطيل أي صلاحية فردية عبر `PATCH /api/v1/care-circle/links/{link_id}` أو الضغط على **`إلغاء ربط الحساب`** (`DELETE /api/v1/care-circle/links/{link_id}`).

### 2.2 الحالات الثلاث لمعاينة المسح في شاشة 30 (`مسح رمز QR`)
1. **`طبيب جديد`:** يعرض بطاقة `د. طارق المنصور (DOC-10245)` مع زر **`+ إرسال طلب اتصال`**.
2. **`متصل سابقاً`:** يعرض شارة `مرتبط بحسابك ✓` مع زرين: **`عرض التفاصيل`** (شاشة 25) و**`محادثة مباشرة`** (شاشة 31).
3. **`طلب معلق`:** يعرض شارة كهرمانية `قيد انتظار الموافقة ⏳` مع زر **`إلغاء الطلب المعلق`**.

### 2.3 النوافذ المنبثقة الثلاث (`Bottom Sheets`) في شاشات المريض (15، 16، 27)
1. **نافذة `+ إضافة` في شاشة 15 (`السجل الصحي`):** تتيح تسجيل قراءة حيوية جديدة (يدوياً أو عبر بلوتوث `BLE GATT / Health Connect` -> شاشة 46) أو إضافة ملاحظة صحية.
2. **نافذة `عرض تقرير الالتزام الأسبوعي` في شاشة 16 (`أدويتي`):** تعرض نسبة التزام المسن بجرعاته خلال آخر 7 أيام (`92% — 26 من 28 جرعة في موعدها`) مع زر مشاركة مع الطبيب.
3. **نافذة `اقرأ النشرة الدوائية المبسطة` في شاشة 27 (`تفاصيل الدواء`):** تعرض نص عمود `drug_catalog.simplified_leaflet_ar` بخط كبير (`كبير ومريح`) مع زر **`🔊 استمع للنشرة المبسطة بصوت سند`**.

## 3. النصوص الكاملة للأسئلة الشائعة (`شاشة 11`) والسياسات القانونية (`شاشة 12`)

### 3.1 الإجابات الرسمية للأسئلة الشائعة الخمسة في شاشة 11 (`المساعدة والدعم`)
1. **كيفية إضافة الأدوية والتذكير بمواعيدها؟** — من تبويب **"أدويتي"** اضغط **"+ إضافة دواء"** أو صوّر الروشتة بالكاميرا من الشاشة الرئيسية؛ يفحص التطبيق تلقائياً أي تداخل دوائي أو تكرار للمادة الفعالة، ويرن بصوت ناطق واضح واهتزاز قبل الموعد بـ 15 دقيقة وعند حلول الموعد.
2. **كيف أضيف طبيب أو مرافق لحسابي؟** — من **"الإعدادات -> فريق الرعاية الصحية -> إضافة شخص جديد +"** ابحث بالاسم أو الكود (`DOC-10245`) أو امسح رمز `QR` الموقّع للربط الفوري.
3. **كيف أستخدم زر الطوارئ SOS؟** — اضغط على زر **`SOS`** المركزي البارز لاختيار: **المستوى الأول** (الاتصال الفوري بالإسعاف الوطني `123` مع إرسال موقعك المؤكد ورسالة `SMS` لعائلتك من السيرفر)، أو **المستوى الثاني** (مكالمة مشفرة ومسجلة مع طبيبك)، أو **المستوى الثالث** (رنين يتجاوز الصامت ورسالة `SMS` لمرافقك العائلي).
4. **كيف أقرأ الروشتة باستخدام الكاميرا؟** — اضغط **"تصوير الروشتة"**؛ يستخرج الذكاء الاصطناعي الأدوية ويطابقها مع قاعدة الدواء المصري، وإذا وُجد تشويش في خط الطبيب أو تشابه بين دواءين (`LASA`)، ينبهك لاختيار التركيز الصحيح بلمسة واحدة قبل الاعتماد.
5. **كيف أتواصل مع الطبيب؟** — من **"رسائل الرعاية الصحية"** يمكنك إرسال رسالة نصية أو صوتية أو استخدام **"ردود سريعة بلمسة واحدة"** (`سؤال عن الجرعة`، `تأكيد الموعد`).

### 3.2 النصوص القانونية الثلاثة في شاشة 12 (`حول التطبيق — متوافقة مع القانون المصري 151 لسنة 2020`)
* **`سياسة الخصوصية وحماية البيانات`:** تشفير كامل لجميع البيانات الصحية محلياً (`AES-256 Hive CE`) وسحابياً (`TLS 1.3 & S3 SSE-KMS`) مع تحكم كامل للمريض في صلاحيات `ABAC` وإلغاء الربط الفوري طبقاً لقانون حماية البيانات الشخصية المصري رقم 151 لسنة 2020.
* **`شروط وأحكام الاستخدام`:** التزام الأطباء بتوثيق شهادة المؤهل العلمي ورقم قيد النقابة، والتزام المستخدم أو مرافقه بتأكيد الجرعات المستخرجة بالكاميرا قبل جدولتها.
* **`إخلاء المسؤولية الطبية والاستشارات`:** التطبيق أداة مساندة لمتابعة الخطة العلاجية الموصوفة ولا يغني عن الفحص السريري؛ وفي الطوارئ الحرجة يُستخدم المستوى الأول للاتصال الفوري بالإسعاف الوطني (`123`).

## 4. مصفوفة التتبع الهندسية الشاملة للـ 47 شاشة (`47-Screen End-to-End Traceability Matrix`)

تربط هذه المصفوفة كل شاشة من الشاشات الـ **47** (`37` شاشة Figma أساسية + `10` شاشات مكملة `38..47`) بمسار `GoRouter`، ووحدة `Bloc/Cubit`، وصندوق `Hive CE`، وعملية `OpenAPI 3.1` في `SANAD_11`، وجدول `PostgreSQL 16` في `SANAD_10`:

| رقم الشاشة | اسم الشاشة في التصميم (`Figma Page / Screen Title`) | مسار `GoRouter` | وحدة `Bloc / Cubit` (`SANAD_06`) | صندوق `Hive CE` | عملية `OpenAPI 3.1` (`SANAD_11`) | جدول `PostgreSQL 16` (`SANAD_10`) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **`01`** | تسجيل حساب مرافق/ممرض (`إنشاء حساب مرافق`) | `/auth/register/caregiver` | `AuthSessionBloc (04)` | `userProfile (0)` | `Op 01: POST /auth/register` | `T01 users`, `T03 caregiver_profiles` |
| **`02`** | تم التحقق بنجاح (`Success Verification`) | `/auth/otp/success` | `OtpAndRecoveryBloc (05)` | `userProfile (0)` | `Op 03: POST /auth/otp/verify` | `T01 users`, `T21 otp_verifications` |
| **`03`** | طوارئ المستوى الأول: الإسعاف (`اتصال بالإسعاف 123`) | `/sos/level-1-ambulance` | `EmergencySosBloc (12)` | `offlineSyncQueue (9)` | `Op 38: POST /sos/trigger` | `T25 sos_incidents`, `T26 breadcrumbs` |
| **`04`** | طوارئ المستوى الثالث: تنبيه العائلة (`إبلاغ المرافق`) | `/sos/level-3-family` | `EmergencySosBloc (12)` | `careCircle (6)` | `Op 38: POST /sos/trigger` | `T25 sos_incidents`, `T27 notifications` |
| **`05`** | طوارئ المستوى الثاني: مكالمة الطبيب (`LiveKit WebRTC`) | `/sos/level-2-doctor-call` | `EmergencySosBloc (12)` | `careCircle (6)` | `Op 44: GET /sos/{id}/webrtc-token` | `T25 sos_incidents`, `T20 attachments` |
| **`06`** | مركز استغاثة الطوارئ الثلاثي (`شاشة SOS الرئيسية`) | `/sos/hub` | `EmergencySosBloc (12)` | `userProfile (0)` | `Op 38, Op 43: POST /sos/{id}/cancel` | `T25 sos_incidents` |
| **`07`** | إدخال كود التحقق واستعادة الحساب (`OTP 4/6 Digits`) | `/auth/otp/verify` | `OtpAndRecoveryBloc (05)` | `userProfile (0)` | `Op 03, Op 04: POST /auth/otp/resend` | `T21 otp_verifications` |
| **`08`** | نسيت كلمة المرور وطلب مساعدة المرافق | `/auth/forgot-password` | `OtpAndRecoveryBloc (05)` | `userProfile (0)` | `Op 12: POST /auth/forgot-password/notify-caregiver` | `T01 users`, `T27 notifications` |
| **`09`** | الملف الشخصي للمريض (`عم أحمد المنشاوي`) | `/patient/profile` | `ProfileSettingsBloc (16)` | `userProfile (0)` | `Op 13: GET /users/me` | `T01 users`, `T02 patient_profiles` |
| **`10`** | تعديل الملف الشخصي وجهات اتصال الطوارئ | `/patient/profile/edit` | `ProfileSettingsBloc (16)` | `userProfile (0)` | `Op 14: PATCH /users/me` | `T01 users`, `T02 patient_profiles` |
| **`11`** | المساعدة والدعم والأسئلة الشائعة (`19800`) | `/settings/help-support` | `ProfileSettingsBloc (16)` | `userProfile (0)` | `Op 13: GET /users/me` | `T33 support_tickets` |
| **`12`** | حول التطبيق والسياسات القانونية (`قانون 151/2020`) | `/settings/about-legal` | `ProfileSettingsBloc (16)` | `userProfile (0)` | `Op 15: DELETE /users/me/erase` | `T01 users`, `T35 audit_logs` |
| **`13`** | تعيين كلمة مرور جديدة (`Reset Password`) | `/auth/reset-password` | `OtpAndRecoveryBloc (05)` | `userProfile (0)` | `Op 03: POST /auth/otp/verify` | `T01 users`, `T22 refresh_tokens` |
| **`14`** | الإعدادات وتخصيص حجم الخط والصوت (`Accessibility`) | `/settings/main` | `AccessibilityCubit (01)` | `userProfile (0)` | `Op 14: PATCH /users/me` | `T02 patient_profiles` |
| **`15`** | السجل الصحي ومؤشر الاستقرار `CSS v2.5` (`98% / 33%`) | `/patient/health-record` | `HealthVitalsBloc (10)` | `vitals (4)`, `doctorNotes (5)` | `Op 33, Op 34, Op 35: GET /vitals/analytics` | `T18 vital_readings`, `T19 doctor_notes` |
| **`16`** | جدول أدويتي اليومي والأسبوعي (`أدويتي`) | `/patient/medications` | `MedicationsBloc (07)` | `medications (1)`, `doseLogs (3)` | `Op 20, Op 26, Op 27: POST /medications/doses/action` | `T11 medications`, `T13 schedules`, `T14 dose_logs` |
| **`17`** | الرئيسية للمريض + `اتكلم مع سند` + `اقتراحات ليومك` | `/patient/home` | `PatientDashboardBloc (06)` + `VoiceAssistantBloc (09)` | `doseLogs (3)`, `dailyRoutine (8)` | `Op 26, Op 31: POST /voice/command`, `Op 61` | `T14 dose_logs`, `T32 daily_routine_logs` |
| **`18`** | إنشاء حساب مريض جديد (`بياناتك الأساسية والصحية`) | `/auth/register/patient` | `AuthSessionBloc (04)` | `userProfile (0)` | `Op 01: POST /auth/register` | `T01 users`, `T02 patient_profiles` |
| **`19`** | اختيار نوع الحساب (`مريض • مرافق • طبيب`) | `/auth/role-selection` | `AuthSessionBloc (04)` | `userProfile (0)` | محلي قبل التسجيل | `T01 users` |
| **`20`** | تسجيل الدخول + البصمة العتادية (`ECDSA P-256`) | `/auth/login` | `AuthSessionBloc (04)` | `userProfile (0)` | `Op 02, Op 08, Op 09: POST /auth/biometric/login` | `T01 users`, `T22 refresh_tokens`, `T23 biometric_keys` |
| **`21`** | شاشة الترحيب التوجيهية 3 (`طوارئ SOS بلمسة واحدة`) | `/onboarding/step-3` | `SplashOnboardingCubit (03)` | `userProfile (0)` | محلي | لا يوجد |
| **`22`** | شاشة الترحيب التوجيهية 2 (`عائلتك وطبيبك معك`) | `/onboarding/step-2` | `SplashOnboardingCubit (03)` | `userProfile (0)` | محلي | لا يوجد |
| **`23`** | شاشة الترحيب التوجيهية 1 (`تذكير ذكي بأدويتك`) | `/onboarding/step-1` | `SplashOnboardingCubit (03)` | `userProfile (0)` | محلي | لا يوجد |
| **`24`** | شاشة الإقلاع (`سَنَد — معك في كل خطوة`) | `/splash` | `SplashOnboardingCubit (03)` | جميع الصناديق (`0..10`) | `Op 05: POST /auth/token/refresh` | `T22 refresh_tokens` |
| **`25`** | تفاصيل الشخص المرتبط وإدارة صلاحيات `ABAC` | `/care-circle/member/:id` | `CareCircleQrBloc (13)` | `careCircle (6)` | `Op 48: PATCH /care-circle/links/{id}`, `Op 49: DELETE` | `T06 care_circle_links` |
| **`26`** | فريق الرعاية الصحية (`الأطباء والمرافقون والصيدلية`) | `/care-circle/list` | `CareCircleQrBloc (13)` | `careCircle (6)` | `Op 47: GET /care-circle/members` | `T06 care_circle_links` |
| **`27`** | تفاصيل الدواء، عداد الأقراص، وطلب إعادة الصرف | `/patient/medications/:id` | `MedicationsBloc (07)` | `medications (1)` | `Op 22, Op 24, Op 63: POST /pharmacy/orders` | `T11 medications`, `T15 refill_requests` |
| **`28`** | إضافة أو تعديل دواء + فحص `SQLite FTS5 & DDI` | `/patient/medications/add` | `MedicationsBloc (07)` | `medications (1)` + `FTS5 DB` | `Op 21: POST /medications`, `Op 23: PATCH` | `T07..T13` (`drug_catalog`, `medications`) |
| **`29`** | صندوق رسائل الرعاية الصحية (`قائمة المحادثات`) | `/chat/rooms` | `HealthcareChatBloc (14)` | `chatMessages (7)` | `Op 50: GET /chat/rooms`, `Op 51: POST` | `T29 chat_rooms`, `T30 chat_messages` |
| **`30`** | إضافة عضو جديد ومسح رمز `QR` الموقّع (`RS256`) | `/care-circle/qr-scan` | `CareCircleQrBloc (13)` | `careCircle (6)` | `Op 45: POST /care-circle/qr-token`, `Op 46: join` | `T06 care_circle_links` |
| **`31`** | غرفة المحادثة المباشرة والردود السريعة والصوتية | `/chat/rooms/:room_id` | `HealthcareChatBloc (14)` | `chatMessages (7)` | `Op 52, Op 53: POST /chat/rooms/{id}/messages` | `T30 chat_messages` |
| **`32`** | مراجعة بيانات الروشتة الممسوحة (`Qwen2-VL + LASA`) | `/patient/ocr/review/:job_id` | `PrescriptionOcrBloc (08)` | `medications (1)` | `Op 28, Op 29, Op 30: POST /ocr/prescriptions/{id}/confirm` | `T16 prescription_ocr_scans`, `T17 items` |
| **`33`** | تسجيل حساب طبيب ورفع شهادة النقابة (`سَنَد الطبيب`) | `/auth/register/doctor` | `AuthSessionBloc (04)` | `userProfile (0)` | `Op 01, Op 17: POST /doctors/me/verification-documents` | `T01 users`, `T04 doctor_profiles`, `T28` |
| **`34`** | ملف المريض السريري الشامل لدى الطبيب (`PAT-20481`) | `/doctor/patients/:id` | `DoctorPortalBloc (17)` | `doctorPortalCache (10)` | `Op 35, Op 54, Op 55: POST /doctor-notes` | `T18 vital_readings`, `T19 doctor_notes` |
| **`35`** | قائمة مرضى الطبيب ومؤشرات استقرارهم (`قائمة المرضى`) | `/doctor/patients` | `DoctorPortalBloc (17)` | `doctorPortalCache (10)` | `Op 47: GET /care-circle/members` | `T06 care_circle_links`, `T02 patient_profiles` |
| **`36`** | جدول مواعيد عيادة الطبيب (`إدارة المواعيد`) | `/doctor/appointments` | `DoctorPortalBloc (17)` | `doctorPortalCache (10)` | `Op 57: GET /appointments`, `Op 59: PATCH` | `T31 appointments` |
| **`37`** | اللوحة الرئيسية لبوابة الطبيب والتنبيهات السريرية | `/doctor/home` | `DoctorPortalBloc (17)` | `doctorPortalCache (10)` | `Op 35, Op 57, Op 67: GET /notifications` | `T18 vital_readings`, `T27 notifications`, `T31` |
| **`38`** | مركز الإشعارات الموحد (`الأدوية • القياسات • الطوارئ`) | `/notifications` | `ProfileSettingsBloc (16)` | `userProfile (0)` | `Op 67: GET /notifications`, `Op 68: PATCH` | `T27 notifications` |
| **`39`** | حجز موعد عيادة أو استشارة عن بُعد للمريض | `/patient/appointments/book` | `ProfileSettingsBloc (16)` | `userProfile (0)` | `Op 58: POST /appointments` | `T31 appointments` |
| **`40`** | إعدادات عيادة الطبيب وساعات العمل والطوارئ | `/doctor/settings` | `DoctorPortalBloc (17)` | `doctorPortalCache (10)` | `Op 18: GET /doctors/me/clinic-settings`, `Op 19` | `T04 doctor_profiles` |
| **`41`** | **[بوابة ويب]** لوحة الإدارة لاعتماد الأطباء بـ `TOTP 2FA` | `/admin/verifications` | `Flutter Web Admin State` | جلسة ويب آمنة | `Op 10, Op 69, Op 70: POST /admin/doctors/{id}/verify` | `T28 admin_verifications`, `T04 doctor_profiles` |
| **`42`** | شاشة انتظار الطبيب قيد التدقيق وإعادة رفع الوثيقة | `/doctor/pending-audit` | `AuthSessionBloc (04)` | `userProfile (0)` | `Op 17: POST /doctors/me/verification-documents` | `T04 doctor_profiles`, `T28 admin_verifications` |
| **`43`** | اللوحة الرئيسية للمرافق ومبدّل المرضى (`Caregiver Home`) | `/caregiver/home` | `CaregiverPortalBloc (15)` | `careCircle (6)` | `Op 47, Op 26, Op 35` | `T06 care_circle_links`, `T02 patient_profiles` |
| **`44`** | خريطة تتبع الطوارئ الحية للمرافق (`Live SOS Map`) | `/caregiver/sos-live-map/:id` | `CaregiverPortalBloc (15)` | `careCircle (6)` | `Op 39: GET /sos/{id}`, `Op 41: acknowledge`, `Op 42` | `T25 sos_incidents`, `T26 breadcrumbs` |
| **`45`** | شاشة تصعيد الجرعة الفائتة الذكية للمرافق | `/caregiver/missed-dose/:id` | `CaregiverPortalBloc (15)` | `doseLogs (3)` | `Op 27: POST /medications/doses/action` | `T14 dose_logs`, `T02 patient_profiles` |
| **`46`** | شاشة إقران أجهزة البلوتوث الطبية (`BLE GATT & RACP`) | `/patient/vitals/ble-pairing` | `BleMedicalDeviceBloc (11)` | `vitals (4)` | `Op 36: POST /vitals/ble-devices`, `Op 37: DELETE` | `T18 vital_readings` |
| **`47`** | **[بوابة ويب]** بوابة الصيدلية المعتمدة (`PH-30120`) | `/pharmacy/orders` | `Flutter Web Pharmacy State` | جلسة ويب آمنة | `Op 64: GET /pharmacy/orders`, `Op 65: PATCH` | `T05 pharmacy_profiles`, `T15 refill_requests` |

## 5. ملخص الحالات الحدية الاثنتي عشرة المغلقة في `v2.5.0-Audited`

1. **قفل `AndroidKeyStore` في وضع `Direct Boot` قبل فك قفل الهاتف:** إرجاع `HiveInitResult.lockedBackgroundMode` وتشغيل منبه صوتي عام بدون لمس الصناديق المشفرة أو مسح المفتاح.
2. **فتح `SQLite FTS5` من `assets/` والرموز الخاصة:** النسخ عبر `rootBundle` إلى `ApplicationDocumentsDirectory`، وتطهير الاستعلام بـ `_sanitizeFtsQuery`، والتشغيل داخل `Persistent Worker Isolate` في `< 1ms`.
3. **تجمد `AudioSession` عند ورود مكالمة `GSM`:** الاستماع لـ `interruptionEventStream` وإعادة `_currentMode = SanadAudioMode.idle` فور بدء المكالمة.
4. **توقف طابور المزامنة (`Head-of-Line Blocking`):** استخدام `ScheduleCreateItem` (`UUIDv7`) و`depends_on_action_id` لعزل العمليات المرفوضة في `dead_letter_sync_logs` (`[TABLE 34]`).
5. **طرد المرافق عبر 4 عمال `Uvicorn`:** استخدام `AsyncRedisManager` ومجموعة `sio:user_sids:{user_id}` في `realtime_hub.py`.
6. **سباق الحالة بين `TAKEN` ومهمة تصعيد `Celery`:** التريجر `trg_dose_logs_state_machine` في PostgreSQL 16 يمنع التراجع من `TAKEN`.
7. **تفرع سلسلة `audit_logs` تحت التزامن:** تقسيم السلسلة حسب `stream_key` مع `pg_advisory_xact_lock(hashtext(stream_key))`.
8. **بطء القلب الحاد مع حاصرات بيتا (`Concor 5mg`):** فرض سقف حرج `CSS <= 25% (CRITICAL)` عند `HR < 45 bpm`.
9. **قيم الحراسة `0x07FF NaN` في أجهزة بلوتوث الضغط والسكر:** فحصها في `Ieee11073Parser.parseSFloat` وإرجاع `double.nan` مع سحب القراءات المخزنة عبر `RACP 0x2A52`.
10. **انقطاع GPS داخل المصعد أو البدروم أثناء الطوارئ:** جعل `latitude/longitude NULLABLE` في `sos_incidents` مع `indoor_fallback_used = true` واستخدام آخر عنوان مؤكد.
11. **تعارض `FlashAttention-2` مع كارت `Colab Tesla T4 (sm_75)` يوم المناقشة:** توفير ملف `requirements-ai-t4-defense.txt` بـ `bitsandbytes 4-bit NF4` و`SDPA`.
12. **إعادة استخدام تحدي البصمة (`Replay Attack`) أو دخول الأدمن بدون `2FA`:** استهلاك التحدي ذرياً بأمر `Redis GETDEL` وفحص `"totp" in claims["amr"]` في `RequireCareCirclePermission`.
