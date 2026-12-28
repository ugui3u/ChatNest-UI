import unittest
from tempfile import TemporaryDirectory
from PIL import Image, ImageDraw
from compare import Path, compare

class Comparison(unittest.TestCase):
    def test_offsets_and_masks(self):
        with TemporaryDirectory() as folder:
            root=Path(folder)
            for i in range(2):
                im=Image.new("RGB",(402,874),"white")
                draw=ImageDraw.Draw(im)
                draw.rectangle((30+3*i,78,44+3*i,86),"black")
                draw.rectangle((345,765,362,779),"black")
                if i: draw.rectangle((0,0,401,49),"red")
                im.save(root/f'{i}.png')
            r=compare(root/'0.png',root/'1.png','history',root)
            self.assertEqual(r['regions']['menu']['xywh_delta_pt'],[3,0,0,0])
            self.assertEqual(r['regions']['mic']['mae'],0)
            with Image.open(root/'heat.png') as heat:
                self.assertEqual(heat.getpixel((1,1)),(0,0,0))
                self.assertEqual(heat.getpixel((30,80))[0],255)
            self.assertTrue(r['suggestions'])

if __name__=='__main__': unittest.main()
