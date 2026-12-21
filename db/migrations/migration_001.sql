BEGIN;

ALTER TABLE products ADD COLUMN IF NOT EXISTS weight_grams INT;
ALTER TABLE products DROP CONSTRAINT IF EXISTS chk_products_weight;
ALTER TABLE products ADD CONSTRAINT chk_products_weight
    CHECK (weight_grams IS NULL OR weight_grams > 0);

CREATE TABLE IF NOT EXISTS tags (
    tag_id   SERIAL PRIMARY KEY,
    name     VARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS product_tags (
    product_id INT NOT NULL REFERENCES products(product_id)
                       ON DELETE CASCADE ON UPDATE CASCADE,
    tag_id     INT NOT NULL REFERENCES tags(tag_id)
                       ON DELETE CASCADE ON UPDATE CASCADE,
    PRIMARY KEY (product_id, tag_id)
);

UPDATE products
   SET weight_grams = 100 + (product_id * 37) % 2000
 WHERE weight_grams IS NULL;

INSERT INTO tags (name) VALUES
    ('новинка'), ('хит'), ('распродажа'), ('премиум')
ON CONFLICT (name) DO NOTHING;

INSERT INTO product_tags (product_id, tag_id)
SELECT p.product_id, 1 + (p.product_id % 4)
FROM products p
WHERE p.product_id % 3 = 0
ON CONFLICT DO NOTHING;

COMMIT;

SELECT COUNT(*) FILTER (WHERE weight_grams IS NOT NULL) AS weighted_products,
       COUNT(*) AS total_products
FROM products;
SELECT COUNT(*) AS product_tags_count FROM product_tags;