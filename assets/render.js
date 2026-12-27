// Renders the logo (720x200) and the bar plates (128 px) to PNG. The app icon PNGs are the logo package's own exports (assets/build.py copies them).
// Usage: node assets/render.js
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
(async () => {
	const b = await chromium.launch();
	const jobs = [['logo', 720, 200]];
	for (const [name, w, h] of jobs) {
		const p = await b.newPage({ viewport: { width: w, height: h } });
		await p.goto('file://' + path.resolve(__dirname, name + '.svg'));
		await p.screenshot({ path: path.resolve(__dirname, name + '.png'), omitBackground: true });
		await p.close();
	}
	// The bar plates (assets/icons/plates/*.svg): 128 px PNGs next to the SVGs.
	for (const name of ['bxos-menu', 'bxos-grid']) {
		const p = await b.newPage({ viewport: { width: 128, height: 128 } });
		const data = fs.readFileSync(path.resolve(__dirname, `icons/plates/${name}.svg`)).toString('base64');
		await p.setContent(`<body style="margin:0;background:transparent"><img id="i" src="data:image/svg+xml;base64,${data}" width="128" height="128" style="display:block"></body>`);
		await p.waitForFunction(() => document.getElementById('i').complete);
		await p.screenshot({ path: path.resolve(__dirname, `icons/plates/${name}.png`), omitBackground: true });
		await p.close();
	}
	await b.close();
})();
