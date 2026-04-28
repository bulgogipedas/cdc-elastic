from __future__ import annotations

import argparse
import random
from decimal import Decimal
from pathlib import Path

import psycopg

PRODUCT_TEMPLATES = {
    "Sepatu": [
        "Sepatu Running Pria",
        "Sneakers Casual Wanita",
        "Sepatu Futsal Lokal",
        "Slip On Kanvas",
    ],
    "Baju": [
        "Kaos Polos Cotton Combed",
        "Kemeja Flanel Pria",
        "Hoodie Fleece Unisex",
        "Blouse Kerja Wanita",
    ],
    "Elektronik": [
        "TWS Bluetooth",
        "Powerbank Fast Charging",
        "Charger Type C 20W",
        "Mouse Wireless Silent",
    ],
    "Tas": [
        "Tas Ransel Laptop 14 Inch",
        "Sling Bag Pria",
        "Tote Bag Kanvas",
        "Travel Pouch Organizer",
    ],
    "Aksesoris": [
        "Jam Tangan Digital",
        "Topi Bucket",
        "Dompet Kartu Kulit",
        "Ikat Pinggang Kasual",
    ],
    "Olahraga": [
        "Matras Yoga Anti Slip",
        "Botol Minum Sport 1L",
        "Resistance Band Set",
        "Jersey Sepeda",
    ],
    "Kecantikan": [
        "Sunscreen SPF 50",
        "Facial Wash Brightening",
        "Serum Niacinamide",
        "Lip Cream Matte",
    ],
    "Rumah": [
        "Rak Serbaguna 4 Susun",
        "Sprei Microfiber",
        "Lampu Tidur LED",
        "Kotak Penyimpanan",
    ],
}

BRANDS = [
    "Nusantara",
    "Merdeka",
    "RasaHome",
    "Lokalin",
    "Sahaja",
    "Andalan",
    "PilihanKita",
]


def build_products(total: int, categories: list[tuple[int, str]]) -> list[tuple]:
    rows = []
    category_map = {category_id: name for category_id, name in categories}
    for idx in range(1, total + 1):
        category_id = random.choice(list(category_map.keys()))
        category_name = category_map[category_id]
        base_name = random.choice(PRODUCT_TEMPLATES.get(category_name, ["Produk Harian"]))
        brand = random.choice(BRANDS)
        name = f"{base_name} {brand} {idx}"
        description = (
            f"{base_name} kualitas premium untuk kebutuhan harian. "
            f"Cocok untuk kategori {category_name.lower()}."
        )
        price = Decimal(random.randrange(25000, 2500000))
        sku = f"{category_name[:3].upper()}-{idx:05d}"
        image_url = f"https://picsum.photos/seed/product-{idx}/400/300"
        stock_quantity = random.randint(0, 500)
        rows.append(
            (
                name,
                description,
                price,
                category_id,
                category_name,
                sku,
                image_url,
                True,
                stock_quantity,
            )
        )
    return rows


def main() -> None:
    parser = argparse.ArgumentParser(description="Seed >=1000 products for CDC demo")
    parser.add_argument("--count", type=int, default=1000)
    parser.add_argument("--host", default="localhost")
    parser.add_argument("--port", type=int, default=5432)
    parser.add_argument("--dbname", default="ecommerce")
    parser.add_argument("--user", default="postgres")
    parser.add_argument("--password", default="postgres")
    args = parser.parse_args()

    if args.count < 1000:
        raise ValueError("count must be >= 1000")

    random.seed(42)
    schema_sql = Path(__file__).resolve().parents[1] / "init-db" / "01_schema.sql"

    conn = psycopg.connect(
        host=args.host,
        port=args.port,
        dbname=args.dbname,
        user=args.user,
        password=args.password,
    )

    with conn, conn.cursor() as cur:
        # Ensure schema exists even if Postgres volume was created before init script was mounted.
        cur.execute(schema_sql.read_text())
        cur.execute("SELECT id, name FROM categories ORDER BY id")
        categories = cur.fetchall()
        if len(categories) == 0:
            raise RuntimeError("categories table is empty; run init-db/01_schema.sql first")

        cur.execute("DELETE FROM stock")
        cur.execute("DELETE FROM products")

        products = build_products(args.count, categories)
        cur.executemany(
            """
            INSERT INTO products (
              name, description, price, category_id, category_name, sku, image_url, is_active, stock_quantity
            ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)
            """,
            products,
        )

        cur.execute("SELECT id, stock_quantity FROM products ORDER BY id")
        product_rows = cur.fetchall()
        stock_rows = [
            (pid, quantity, random.choice(["jakarta", "surabaya", "bandung"]))
            for pid, quantity in product_rows
        ]
        cur.executemany(
            "INSERT INTO stock (product_id, quantity, warehouse) VALUES (%s, %s, %s)",
            stock_rows,
        )

        cur.execute("SELECT COUNT(*) FROM products")
        total_products = cur.fetchone()[0]
        cur.execute("SELECT COUNT(*) FROM stock")
        total_stock = cur.fetchone()[0]

    print(f"Seed complete: products={total_products}, stock={total_stock}")


if __name__ == "__main__":
    main()
