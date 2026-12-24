# JengaEdu KSh 7,000 support contribution

- Suggested contribution: **KSh 7,000 per school per academic term (three months)**.
- M-Pesa Send Money: **0718134443**.
- Recipient: **Korir Shadrack Kipkemoi**.
- Do not use PayBill, Buy Goods or Pochi for this contribution.
- Schools may submit an M-Pesa transaction reference for developer review.
- The developer verifies the receipt and updates the payment ledger in the developer dashboard.
- **No activation code is required.** Payment status does not control access to school features.
- Unpaid and expired schools continue using JengaEdu and see the red heart reminder only.

## Supabase

Apply `supabase/migrations/202612220001_termly_price_7000_send_money.sql`, the owner dashboard and manual review migrations if not already installed, then apply `supabase/migrations/202612240001_nonblocking_school_access_and_payment_review.sql` last. Back up the live database first. Do not delete or reset school data.
