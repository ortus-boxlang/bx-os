<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 512 512" width="512" height="512" role="img" aria-label="gliff">
<!-- BxOS Tiles icon set. Copyright Ortus Solutions and Luis Majano. Apache License 2.0. -->
<title>gliff</title>
<defs>
<linearGradient id="bxt-f" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}" stop-opacity=".86"/><stop offset="1" stop-color="{{ icon_body }}" stop-opacity=".94"/></linearGradient>
<linearGradient id="bxt-g" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff" stop-opacity=".34"/><stop offset=".5" stop-color="#fff" stop-opacity=".06"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>
<filter id="bxt-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="10" stdDeviation="12" flood-color="{{ icon_shadow }}" flood-opacity=".42"/></filter>
</defs>
<g filter="url(#bxt-sh)"><rect x="24" y="24" width="464" height="464" rx="104" fill="url(#bxt-f)"/></g>
<rect x="24" y="24" width="464" height="232" rx="104" fill="url(#bxt-g)"/>
<rect x="25" y="25" width="462" height="462" rx="103" fill="none" stroke="#fff" stroke-opacity=".28" stroke-width="2"/>
<svg x="105" y="105" width="302" height="302" viewBox="0 0 512 512">
  <title>gliff</title>
  <defs><linearGradient id="main" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_mark_hi }}"/><stop offset=".55" stop-color="{{ icon_mark }}"/><stop offset="1" stop-color="{{ icon_yellow_lo }}"/></linearGradient><linearGradient id="bxp" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="{{ icon_paper }}"/></linearGradient><linearGradient id="bxd" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}"/><stop offset="1" stop-color="{{ icon_ink }}"/></linearGradient><filter id="bxos-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="6.0" stdDeviation="8.0" flood-color="#000" flood-opacity=".38"/></filter>
    
  </defs>
<g filter="url(#bxos-sh)">
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- The stand. -->
    <rect x="236" y="330" width="40" height="64" fill="{{ icon_shadow_soft }}" transform="translate(0 6)"/>
    <rect x="236" y="330" width="40" height="64" fill="url(#bxp)"/>
    <rect x="164" y="382" width="184" height="28" rx="14" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <rect x="164" y="382" width="184" height="28" rx="14" fill="url(#bxp)"/>
    <!-- The screen; one hard shadow, as Hype's slides. -->
    <rect x="76" y="96" width="360" height="248" rx="22" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <rect x="76" y="96" width="360" height="248" rx="22" fill="url(#main)"/>
    <!-- The pointer driving it from another machine, raised off the screen. -->
    <path d="M222 140V286L258 252L284 306L316 291L290 238H340Z" fill="{{ icon_shadow_soft }}" stroke="{{ icon_shadow_soft }}" stroke-width="16" stroke-linejoin="round" transform="translate(0 8)"/>
    <path d="M222 140V286L258 252L284 306L316 291L290 238H340Z" fill="url(#bxp)" stroke="{{ icon_paper }}" stroke-width="16" stroke-linejoin="round"/>
  </g>
</g>
</svg>
</svg>
