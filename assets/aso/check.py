"""Validate the four App Store locales and both capture sizes."""
from pathlib import Path
import struct
from xml.etree import ElementTree

site = {node.text for node in ElementTree.parse('docs/sitemap.xml').findall('.//{*}loc')}
for lang in ('en-US', 'ja', 'zh-Hans', 'zh-Hant'):
    directory = Path('fastlane/metadata') / lang

    def field(name):
        return (directory / (name + '.txt')).read_text().strip()

    for name, limit in [('name', 30), ('subtitle', 30), ('promotional_text', 170), ('description', 4000)]:
        assert 0 < len(field(name)) <= limit, (lang, name)
    terms = field('keywords').lower().split(',')
    assert len(terms) == len(set(terms)) and all(term.strip() == term and term for term in terms)
    assert len(field('keywords').encode('utf-8')) <= 100, lang
    assert field('support_url') in site and field('privacy_url') in site
    images = Path('.build/aso/screenshots') / lang
    for size, dimensions in [('large', (1320, 2868)), ('medium', (1206, 2622))]:
        frames = sorted(images.glob(size + '-*.png'))
        assert len(frames) == 5, frames
        for frame, number, topic in zip(frames, range(1, 6), ['level', 'composition', 'hotspots', 'history', 'experiment']):
            assert frame.name == f'{size}-{number:02d}-{topic}.png'
            with frame.open('rb') as f:
                assert f.read(8) == b'\x89PNG\r\n\x1a\n'
                f.seek(16)
                assert struct.unpack('>IIBB', f.read(10)) == (*dimensions, 8, 2), frame
            if number <= 3:
                assert (Path('docs/launch') / lang / (topic + '.jpg')).is_file()
    print(lang, len(field('keywords').encode('utf-8')), 'keyword bytes, 10 opaque RGB images verified')
