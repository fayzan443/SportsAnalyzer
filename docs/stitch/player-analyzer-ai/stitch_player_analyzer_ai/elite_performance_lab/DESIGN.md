---
name: Volt Athletic AI
colors:
  surface: '#111415'
  surface-dim: '#111415'
  surface-bright: '#373a3b'
  surface-container-lowest: '#0c0f10'
  surface-container-low: '#191c1d'
  surface-container: '#1d2021'
  surface-container-high: '#272a2b'
  surface-container-highest: '#323536'
  on-surface: '#e1e3e4'
  on-surface-variant: '#c6c9ac'
  inverse-surface: '#e1e3e4'
  inverse-on-surface: '#2e3132'
  outline: '#909379'
  outline-variant: '#454933'
  surface-tint: '#b8d300'
  primary: '#fffeff'
  on-primary: '#2c3400'
  primary-container: '#d2f000'
  on-primary-container: '#5c6b00'
  inverse-primary: '#576500'
  secondary: '#adc6ff'
  on-secondary: '#002e69'
  secondary-container: '#0264d3'
  on-secondary-container: '#e0e8ff'
  tertiary: '#ffffff'
  on-tertiary: '#2f3131'
  tertiary-container: '#e2e2e2'
  on-tertiary-container: '#636465'
  error: '#ffb4ab'
  on-error: '#690005'
  error-container: '#93000a'
  on-error-container: '#ffdad6'
  primary-fixed: '#d2f001'
  primary-fixed-dim: '#b8d300'
  on-primary-fixed: '#191e00'
  on-primary-fixed-variant: '#414c00'
  secondary-fixed: '#d8e2ff'
  secondary-fixed-dim: '#adc6ff'
  on-secondary-fixed: '#001a41'
  on-secondary-fixed-variant: '#004494'
  tertiary-fixed: '#e2e2e2'
  tertiary-fixed-dim: '#c6c6c7'
  on-tertiary-fixed: '#1a1c1c'
  on-tertiary-fixed-variant: '#454747'
  background: '#111415'
  on-background: '#e1e3e4'
  surface-variant: '#323536'
  volt-green: '#d2f000'
  data-blue: '#4b8eff'
  surface-ink: '#111415'
  surface-glass: rgba(29, 32, 33, 0.6)
  outline-muted: rgba(144, 147, 120, 0.3)
typography:
  display-lg:
    fontFamily: Inter
    fontSize: 64px
    fontWeight: '800'
    lineHeight: '1'
    letterSpacing: -0.04em
  headline-lg:
    fontFamily: Inter
    fontSize: 32px
    fontWeight: '700'
    lineHeight: '1.2'
  headline-md:
    fontFamily: Inter
    fontSize: 24px
    fontWeight: '700'
    lineHeight: '1.2'
  body-md:
    fontFamily: Inter
    fontSize: 16px
    fontWeight: '400'
    lineHeight: '1.5'
  label-md:
    fontFamily: JetBrains Mono
    fontSize: 14px
    fontWeight: '500'
    lineHeight: '1.2'
    letterSpacing: 0.1em
  label-sm:
    fontFamily: JetBrains Mono
    fontSize: 10px
    fontWeight: '700'
    lineHeight: '1'
    letterSpacing: 0.05em
rounded:
  sm: 0.25rem
  DEFAULT: 0.5rem
  md: 0.75rem
  lg: 1rem
  xl: 1.5rem
  full: 9999px
spacing:
  xs: 4px
  sm: 8px
  md: 16px
  lg: 24px
  xl: 32px
  2xl: 48px
  3xl: 64px
  container_margin: 16px
  gutter: 12px
---

## Brand & Style
Volt Athletic AI is a high-performance, precision-focused platform designed for elite athletes and data-driven training. The brand personality is aggressive, technical, and premium. 

The visual style is a fusion of **Glassmorphism** and **High-Contrast Dark Mode**. It utilizes deep, "inked" surfaces contrasted with a "Volt Green" accent color to signify energy and real-time analysis. The aesthetic draws inspiration from professional sports broadcasting and medical-grade diagnostics, using sharp typography and glowing data visualizations to create an immersive, futuristic training environment.

## Colors
The palette is centered on a "Volt" primary color (#d2f000) that functions as the primary action and success indicator. This is set against a foundation of "Surface Ink" (#111415), creating a maximum-contrast environment that reduces eye strain in high-focus scenarios.

- **Primary (Volt):** Used for critical data highlights, primary actions, and progress indicators.
- **Secondary (Data Blue):** Reserved for technical metadata, badges, and secondary interactive elements.
- **Surface Strategy:** Deep blacks for the base, with translucent glass layers (60% opacity) for cards and modals to create a sense of sophisticated depth.
- **Functional Colors:** Errors use a desaturated red (#ffb4ab) to maintain the dark aesthetic without breaking the high-tech feel.

## Typography
The system uses a dual-font approach. **Inter** handles all primary communication, providing a clean, neutral, and highly legible foundation for headlines and body text. 

**JetBrains Mono** is used for all "technical" data points, labels, and metadata. This monospaced font reinforces the "AI/Analytical" nature of the platform, ensuring that numeric values and technical specs feel precise and distinct from narrative text. High-level scores use an extra-bold weight of Inter with tight letter-spacing to evoke a sense of power and impact.

## Layout & Spacing
The layout follows a **Fluid Grid** model with a heavy emphasis on a "Bento Box" structure for dashboard views. 

- **Mobile:** Single column with 16px horizontal margins. Horizontal scrolling sections are used for quick actions to preserve vertical space.
- **Desktop/Tablet:** 12-column grid with 24px gutters. Elements span in blocks of 4, 8, or 12 to maintain a rhythmic hierarchy.
- **Rhythm:** An 8px base unit (unit-8) drives all padding and margin decisions. Cards use `lg` (24px) internal padding to ensure data density doesn't feel cramped.

## Elevation & Depth
Depth is communicated through **Glassmorphism and Tonal Layering** rather than traditional drop shadows.

- **Base Layer:** The deepest level is the `#111415` background.
- **Mid Layer (Cards):** Uses a 60% opaque surface with a 20px backdrop blur. This layer is defined by a 1px solid border (`outline-muted`) to create crisp separation.
- **Top Layer (Active/Glow):** Interactive data points (like the Gauge) use "Volt Glow" — a drop-shadow with the primary color at low opacity (40%) and high spread to simulate a light-emitting diode.
- **Interaction:** On hover/active states, surfaces increase in brightness slightly rather than lifting, maintaining a flat, technical profile.

## Shapes
The shape language is modern and architectural. Standard containers use a 1rem (16px) radius (`rounded-xl`), which balances the aggressive typography with a more approachable, premium interface feel. 

Small interactive elements like buttons and input fields utilize a 0.75rem (12px) radius. Avatars and specific action triggers (like the "Record" FAB) are strictly circular to break the grid's rigidity and highlight core functions.

## Components
- **Buttons:** Primary buttons use the full "Volt" color with dark text. Secondary buttons utilize the "Glass Panel" style with a primary-colored border. All buttons must have an `active:scale-95` transition for tactile feedback.
- **Cards:** Must use the `glass-panel` class (backdrop-blur + semi-transparent border). Hierarchy within cards is achieved using JetBrains Mono for subtitles and Inter for headings.
- **Data Gauges:** Large circular progress indicators using high-stroke-weight SVGs with rounded line-caps. The active path must include the "Volt Glow" filter.
- **Navigation:** The bottom bar uses a high-blur (20px) background with a thin top border. The active state is indicated by the Primary color and a slight scale-up of the icon.
- **Badges:** Small, all-caps labels using `label-sm` typography with high letter spacing. Use low-opacity background fills of the secondary color.