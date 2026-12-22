import 'package:flutter_test/flutter_test.dart';
import 'package:nextfit/screens/wardrobe.dart';

void main() {
  test('the product name in what shop apps share', () {
    final cases = {
      'Check out this product on Amazon: Allen Solly Men\'s Slim Fit Cotton Shirt\nhttps://amzn.in/d/abc123': "Allen Solly Men's Slim Fit Cotton Shirt",
      'Allen Solly Men\'s Regular Fit Polo T-Shirt (ASKPCRGP123456_Navy Blue_Large) : https://amzn.in/d/0bCdEf': "Allen Solly Men's Regular Fit Polo T-Shirt",
      'Check out Peter England Men Solid Casual Light Blue Shirt on Flipkart for ₹899 https://dl.flipkart.com/s/xyz': 'Peter England Men Solid Casual Light Blue Shirt',
      'Hey! Check out this Levi\'s Men 511 Slim Fit Jeans on Flipkart https://dl.flipkart.com/s/abc': "Levi's Men 511 Slim Fit Jeans",
      'Roadster Men Black Solid Sneakers\nhttps://myntr.it/abcd': 'Roadster Men Black Solid Sneakers',
      'Check out this product on Amazon https://amzn.in/d/abc': null,
      'https://dl.flipkart.com/s/xyz': null,
      '': null,
    };
    for (final MapEntry(:key, :value) in cases.entries) {
      expect(productName(key), value, reason: key);
    }
  });
}
