#!/usr/bin/env python3
"""Reads the shop's invoice files, and prints one line for each: number, customer, quantity, product, total, time.
Only reads. Usage: sudo python3 invoices_to_csv.py /data/invoices"""
import csv, datetime, pathlib, re, sys

out = csv.writer(sys.stdout, lineterminator="\n")
for file in pathlib.Path(sys.argv[1]).glob("invoice-*.txt"):
    found = re.fullmatch(r"Invoice (\d+)\n(.+)\n(\d+) x (.+)\nTotal: \$([\d.]+)\n", file.read_text())
    if not found:
        sys.exit(f"Stopped. Look at this file, it's not a normal invoice: {file}")
    number, customer, quantity, product, total = found.groups()
    # The shop writes the file when the customer orders, so the file's time is the order's time
    time = datetime.datetime.fromtimestamp(file.stat().st_mtime, datetime.timezone.utc)
    out.writerow([number, customer, quantity, product, total, time.isoformat()])
