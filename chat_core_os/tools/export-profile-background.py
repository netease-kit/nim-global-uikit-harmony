"""从归档最终 SVG 导出联系人背景，不包含页面或用户数据。

用法：/usr/bin/python3 tools/export-profile-background.py [contacts.svg[.gz]]
省略参数时使用工程内 20261207-final/02-contacts.svg.gz。
依赖：Pillow（仅设计资源导出，不是应用运行依赖）。
"""
import argparse
import base64
import gzip
import io
import re
import xml.etree.ElementTree as ET
from pathlib import Path
from PIL import Image, ImageFilter


def translate(value):
    values = [float(part) for part in re.fullmatch(r'matrix\(([^)]+)\)', value).group(1).split()]
    assert values[:4] == [1, 0, 0, 1], '背景存在新的缩放或旋转，需重新核对。'
    return values[4:]


def export(svg_path):
    raw = svg_path.read_bytes()
    if svg_path.suffix == '.gz':
        raw = gzip.decompress(raw)
    root = ET.fromstring(raw)
    nodes = {node.attrib['id']: node for node in root.iter() if 'id' in node.attrib}
    image = nodes['img_23']
    href = next(value for key, value in image.attrib.items() if key.endswith('href'))
    source = Image.open(io.BytesIO(base64.b64decode(href.split(',', 1)[1]))).convert('RGB')
    assert source.size == (int(image.attrib['width']), int(image.attrib['height']))
    image_use = next(node for node in root.iter() if any(value == '#img_23' for value in node.attrib.values()))
    parent = next(node for node in root.iter() if image_use in list(node))
    image_x, image_y = translate(image_use.attrib['transform'])
    screen = list(nodes[parent.attrib['clip-path'][5:-1]])[0]
    clip = list(nodes['clip_34'])[0]
    mask_group = list(nodes['mask_2'])[1]
    mask_rect = list(mask_group)[1]
    mask_x, mask_y = translate(mask_rect.attrib['transform'])
    gradient = nodes['gradient_0']
    matrix = [float(part) for part in re.fullmatch(r'matrix\(([^)]+)\)', gradient.attrib['gradientTransform']).group(1).split()]
    vector_x, vector_y, _, _, origin_x, origin_y = matrix
    blur = nodes[parent.attrib['filter'][5:-1]]
    blur_radius = float(list(blur)[0].attrib['stdDeviation'])
    padding_x, padding_y = image_x - float(blur.attrib['x']), image_y - float(blur.attrib['y'])
    output_width = int(screen.attrib['width'])
    # 页面背景高 430vp；底部渐变已回到表面色，不把系统状态栏尺寸写入页面。
    output_height = 430
    scale = 2
    mask = Image.new('L', (source.width * scale, source.height * scale), 0)
    pixels = mask.load()
    for y in range(int(clip.attrib['height']) * scale):
        for x in range(int(clip.attrib['width']) * scale):
            t = (vector_x * (x / scale - mask_x - origin_x) +
                 vector_y * (y / scale - mask_y - origin_y)) / (vector_x**2 + vector_y**2)
            pixels[x, y] = round(255 * (1 - max(0, min(1, t))))

    resources = Path(__file__).resolve().parents[1] / 'src/main/resources'
    for qualifier, background in [('base', (255, 255, 255)), ('dark', (17, 20, 24))]:
        bitmap = source.copy()
        if qualifier == 'dark':
            bitmap = Image.merge('RGB', tuple(bitmap.convert('L').point(
                lambda value, channel=channel: channel + (255 - value) * .16) for channel in background))
        bitmap = bitmap.resize(mask.size, Image.Resampling.LANCZOS).convert('RGBA')
        bitmap.putalpha(mask)
        canvas = Image.new('RGBA', (round(float(blur.attrib['width']) * scale),
                                    round(float(blur.attrib['height']) * scale)), background + (255,))
        canvas.alpha_composite(bitmap, (round(padding_x * scale), round(padding_y * scale)))
        canvas = canvas.convert('RGB').filter(ImageFilter.GaussianBlur(blur_radius * scale))
        start_x = round((float(screen.attrib['x']) - image_x + padding_x) * scale)
        start_y = round((float(screen.attrib['y']) - image_y + padding_y) * scale)
        result = canvas.crop((start_x, start_y, start_x + output_width * scale, start_y + output_height * scale))
        target = resources / qualifier / 'media/os_profile_background.png'
        result.save(target, optimize=True)
        print(qualifier, result.size, target.stat().st_size)


if __name__ == '__main__':
    default_svg = Path(__file__).resolve().parents[2] / 'docs/design-previews/20261207-final/02-contacts.svg.gz'
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('svg', nargs='?', type=Path, default=default_svg)
    export(parser.parse_args().svg)
