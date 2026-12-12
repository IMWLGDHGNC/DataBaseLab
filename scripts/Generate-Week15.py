"""Build a deterministic, fictional milk-tea shop history for SQL Server."""
import argparse
import json
import random
from collections import deque
from datetime import date, datetime, time, timedelta
from pathlib import Path

START = date(2026, 9, 13)
DAYS = 90
SEED = 20261212
# Product, name, unit price in CNY, weekly target in cups, relative popularity.
MENU = [
    ("W15T01", "珍珠奶茶", 14, 235, 28),
    ("W15T02", "茉莉奶绿", 13, 205, 23),
    ("W15T03", "焙火乌龙奶茶", 16, 175, 19),
    ("W15T04", "黑糖鲜奶", 18, 140, 15),
    ("W15T05", "桂花乌龙", 12, 100, 10),
    ("W15T06", "芋泥奶茶", 17, 65, 5),
]


def demand(day):
    """Expected completed orders before trend and noise, with official make-up days."""
    if date(2026, 9, 25) <= day <= date(2026, 9, 27):
        return 43
    if date(2026, 10, 1) <= day <= date(2026, 10, 7):
        return 48
    if day in (date(2026, 9, 20), date(2026, 10, 10)):
        return 24
    return 34 if day.weekday() >= 5 else 24


def generate():
    rng = random.Random(SEED)
    products = [{"id": sku, "name": name, "price": price} for sku, name, price, _, _ in MENU]
    skus = [p["id"] for p in products]
    weights = [p[4] for p in MENU]
    available = {sku: deque() for sku in skus}
    batches, orders, items, allocations = [], [], [], []

    def receive(day):
        # Place the replenishment after the preceding day's sales. No look-ahead.
        for sku, _, _, target, _ in MENU:
            qty = target - sum(left for _, left in available[sku])
            if not qty:
                continue
            batch = f"W15B{len(batches) + 1:03d}"
            at = datetime.combine(day - timedelta(days=1), time(22, 30))
            batches.append(dict(id=batch, sku=sku, qty=qty, received=at))
            available[sku].append([batch, qty])

    def order(at, status):
        number = f"W15O{len(orders) + 1:04d}"
        started = at - timedelta(minutes=6)
        ended = at if status in ("已完成", "已取消") else None
        orders.append(dict(id=number, created=started, status=status, ended=ended))
        basket = rng.choices(skus, weights, k=1)
        if rng.random() < 0.32:
            basket.append(rng.choice([sku for sku in skus if sku != basket[0]]))
        for sku in basket:
            qty = rng.choices([1, 2, 3], [65, 28, 7])[0]
            item = f"W15I{len(items) + 1:04d}"
            items.append(dict(id=item, order=number, sku=sku, qty=qty))
            # A line can span lots. Cancelled orders release their locks immediately.
            lots = available[sku]
            needed = qty
            for lot in lots:
                take = min(needed, lot[1])
                allocations.append(dict(id=f"W15R{len(allocations) + 1:04d}",
                                        item=item, batch=lot[0], qty=take))
                if status != "已取消":
                    lot[1] -= take
                needed -= take
                if needed == 0:
                    break
            if needed:
                raise ValueError(f"Insufficient stock for {sku} at {at}")
            while lots and lots[0][1] == 0:
                lots.popleft()

    for index in range(DAYS):
        day = START + timedelta(days=index)
        if index % 7 == 0:
            receive(day)
        if day == date(2026, 11, 5):  # Simulated full-day closure.
            continue
        count = demand(day) + index // 30 + rng.randint(-4, 4)
        for j in range(count):
            at = datetime.combine(day, time(8, 30)) + timedelta(minutes=13 * j + rng.randrange(5))
            # Include midnight and an order paid in training but completed in testing.
            if index in (0, 72) and j == 0:
                at = datetime.combine(day, time.min)
            order(at, "已完成")
        if index % 4 == 0:
            order(datetime.combine(day, time(21)), "已取消")
        if index == DAYS - 1:
            order(datetime.combine(day, time(22)), "待支付")
            order(datetime.combine(day, time(22, 10)), "待出库")
            order(datetime.combine(day, time(23, 59, 59)), "已完成")
    return dict(products=products, batches=batches, orders=orders, items=items, allocations=allocations)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="New JSON file in an existing directory")
    args = parser.parse_args()
    with args.output.open("x", encoding="utf-8") as out:
        json.dump(generate(), out, ensure_ascii=False, default=datetime.isoformat)
