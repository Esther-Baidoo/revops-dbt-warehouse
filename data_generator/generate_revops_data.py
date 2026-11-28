import json
import random
from datetime import datetime, timedelta
from faker import Faker
import numpy as np
import pandas as pd

fake = Faker()
Faker.seed(42)
np.random.seed(42)
random.seed(42)

NUM_ACCOUNTS = 2000
NUM_OPPS = 5000
NUM_EVENTS = 100000

print("1. Generating messy Salesforce Accounts...")
accounts = []
for i in range(1, NUM_ACCOUNTS + 1):
    company = fake.company()
    domain = company.lower().replace(" ", "").replace(",", "").replace(".", "") + ".com"
    accounts.append({
        "account_id": f"001_{i:05d}",
        "account_name": company,
        "website_domain": domain,
        "industry": random.choice(["SaaS", "FinTech", "Healthcare", "Retail", None]),
        "employee_count": int(np.random.lognormal(mean=4.5, sigma=1.2)),
        "account_tier": random.choice(["Enterprise", "Mid-Market", "SMB"]),
        "created_at": fake.date_time_between(start_date="-3y", end_date="-1y").isoformat()
    })

# Inject 5% messy duplicate accounts (different ID, slightly altered name, same domain)
for i in range(100):
    dup = random.choice(accounts).copy()
    dup["account_id"] = f"001_{NUM_ACCOUNTS + i + 1:05d}"
    dup["account_name"] = dup["account_name"].upper() + " INC"
    accounts.append(dup)

df_accounts = pd.DataFrame(accounts)
df_accounts.to_csv("raw_salesforce_accounts.csv", index=False)

print("2. Generating Opportunities (Log-Normal Deal Sizes)...")
opps = []
stages = ["Closed Won", "Closed Lost", "Negotiation", "Discovery", "Proposal"]
for i in range(1, NUM_OPPS + 1):
    acc = random.choice(accounts[:NUM_ACCOUNTS])
    created = datetime.fromisoformat(acc["created_at"]) + timedelta(days=random.randint(1, 300))
    stage = np.random.choice(stages, p=[0.30, 0.35, 0.15, 0.10, 0.10])
    # Realistic B2B deal distribution: median ~$25k, long tail up to $500k+
    amount = round(float(np.random.lognormal(mean=10.1, sigma=0.9)), 2)
    opps.append({
        "opportunity_id": f"006_{i:06d}",
        "account_id": acc["account_id"],
        "opportunity_name": f"{acc['account_name']} - {random.choice(['New Business', 'Expansion', 'Renewal'])}",
        "stage_name": stage,
        "amount": amount if random.random() > 0.02 else -amount, # 2% dirty negative amounts for dbt tests
        "discount_pct": round(random.choice([0, 0, 0.05, 0.10, 0.15, 0.25]), 2),
        "close_date": (created + timedelta(days=random.randint(15, 90))).date().isoformat(),
        "updated_at": (created + timedelta(days=random.randint(1, 120))).isoformat()
    })

df_opps = pd.DataFrame(opps)
df_opps.to_csv("raw_salesforce_opportunities.csv", index=False)

print("3. Generating Stripe Invoices (with missing CRM IDs)...")
invoices = []
won_opps = df_opps[df_opps["stage_name"] == "Closed Won"]
acc_lookup = df_accounts.set_index("account_id")["website_domain"].to_dict()

for idx, row in won_opps.iterrows():
    # Generate 1 to 12 monthly invoices per won deal
    for m in range(random.randint(1, 12)):
        inv_date = datetime.fromisoformat(row["close_date"]) + timedelta(days=30 * m)
        if inv_date > datetime.now():
            continue
        # 5% missing account_id -> forces SQL join on customer_domain in dbt
        has_crm_id = random.random() > 0.05
        invoices.append({
            "invoice_id": f"in_{fake.lexify(text='????????????')}",
            "crm_account_id": row["account_id"] if has_crm_id else None,
            "customer_domain": acc_lookup[row["account_id"]],
            "invoice_date": inv_date.date().isoformat(),
            "amount_billed": round(abs(row["amount"]) / 12, 2),
            "status": np.random.choice(["paid", "open", "void", "uncollectible"], p=[0.88, 0.06, 0.03, 0.03])
        })

df_invoices = pd.DataFrame(invoices)
df_invoices.to_csv("raw_stripe_invoices.csv", index=False)

print("4. Generating JSON Product Telemetry Logs...")
features = ["dashboard_view", "sql_runner", "csv_export", "api_call", "scheduled_sync"]
with open("raw_product_events.jsonl", "w") as f:
    for i in range(NUM_EVENTS):
        acc = random.choice(accounts[:NUM_ACCOUNTS])
        event = {
            "event_id": f"evt_{i:07d}",
            "event_timestamp": fake.date_time_between(start_date="-180d", end_date="now").isoformat(),
            "account_id": acc["account_id"],
            "user_email": f"{fake.user_name()}@{acc['website_domain']}",
            "event_type": random.choice(features),
            "metadata": {
                "duration_ms": int(np.random.exponential(scale=450)),
                "is_admin": random.choice([True, False]),
                "source_app": random.choice(["web", "api", "cli"])
            }
        }
        f.write(json.dumps(event) + "\n")

print("Done! Generated 4 files ready for Snowflake.")