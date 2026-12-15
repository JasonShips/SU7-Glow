import unittest
from unittest.mock import patch
import box_id


class PublicID(unittest.TestCase):
    @patch('box_id.request')
    def test_address(self, send):
        for bad in ('', 'localhost', '127.0.0.1', '8.8.8.8', '192.168.1.255', '10.0.1.0/24', '::1'):
            with self.assertRaises(ValueError):
                box_id.read_id(bad)
        send.assert_not_called()

    @patch('box_id.request')
    def test_query(self, send):
        def reply(ip, port, data, size):
            self.assertEqual(ip, '192.168.1.42')
            if port == 48632:
                self.assertEqual(data[:6], b'GL\x02\0\0\0')
                return b'GL\x82\0\x01\0'+data[6:]
            self.assertEqual((port, data), (54321, b'\x21\x31\0\x20'+b'\xff'*28))
            return b'\x21\x31\0\x20'+bytes(4)+bytes.fromhex('0012abef')+bytes(20)
        send.side_effect = reply
        self.assertEqual(box_id.read_id('192.168.1.42'), '0012ABEF')
        self.assertEqual(send.call_count, 2)

    @patch('box_id.request', return_value=bytes(8))
    def test_unrelated(self, send):
        with self.assertRaises(ValueError):
            box_id.read_id('192.168.1.42')
        self.assertEqual(send.call_count, 1)


if __name__ == '__main__':
    unittest.main()
