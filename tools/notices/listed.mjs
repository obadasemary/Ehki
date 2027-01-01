import { appendFileSync } from 'fs';

export const listed = (out) => ({
	name: 'listed',
	enforce: 'post',
	generateBundle(_, bundle) {
		for (const part of Object.values(bundle)) {
			if (part.type !== 'chunk') continue;
			for (const [id, module] of Object.entries(part.modules)) {
				if (module.renderedLength > 0) appendFileSync(out, `${id}\n`);
			}
		}
	}
});
