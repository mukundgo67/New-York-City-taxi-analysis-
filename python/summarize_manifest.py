import pandas as pd

m = pd.read_csv("docs/manifest.csv")
print(m["status"].value_counts())

m["taxi"] = m["file"].str.split("_").str[0]
summary = m.groupby("taxi").agg(
    files=("file", "count"),
    rows=("rows", "sum"),
    gb=("bytes", lambda s: s.sum() / 1e9),
)
print(summary)
print("total rows:", int(m["rows"].sum()))