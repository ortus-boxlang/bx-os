<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Alacritty</title>
  <defs><linearGradient id="main" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_green_hi }}"/><stop offset=".55" stop-color="{{ icon_green }}"/><stop offset="1" stop-color="{{ icon_green_lo }}"/></linearGradient><linearGradient id="bxp" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="{{ icon_paper }}"/></linearGradient><linearGradient id="bxd" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}"/><stop offset="1" stop-color="{{ icon_ink }}"/></linearGradient><filter id="bxos-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="6.0" stdDeviation="8.0" flood-color="#000" flood-opacity=".38"/></filter>
    
    <path id="logo" d="m10.065 0-8.57 21.269h3.595l6.91-16.244 6.91 16.244h3.594l-8.57-21.269zm1.935 9.935c-0.76666 1.8547-1.5334 3.7094-2.298 5.565 1.475 4.54 1.475 4.54 2.298 8.5 0.823-3.96 0.823-3.96 2.297-8.5-0.76637-1.8547-1.5315-3.7099-2.297-5.565z"/>
  </defs>
<g filter="url(#bxos-sh)">
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- The terminal; one hard shadow, as Hype's slides. -->
    <rect x="84" y="84" width="344" height="344" rx="26" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <rect x="84" y="84" width="344" height="344" rx="26" fill="url(#bxd)" stroke="{{ icon_edge }}" stroke-width="3"/>
    <g transform="translate(136 136) scale(10)">
      <use href="#logo" fill="{{ icon_shadow_soft }}" transform="translate(0 0.8)"/>
      <use href="#logo" fill="url(#main)"/>
    </g>
  </g>
</g>
</svg>
