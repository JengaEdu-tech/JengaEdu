# JengaEdu KSh 7,000 subscription update

- Price: KSh 7,000 per school per academic term (three months).
- Payment method: M-Pesa **Send Money** to 0718134443.
- Recipient name: Korir Shadrack Kipkemoi.
- Do not use PayBill, Buy Goods or Pochi for this subscription.
- The school submits the M-Pesa transaction code for manual verification.
- The JengaEdu owner verifies payment and issues a school-specific activation code.

## Supabase deployment
Run `supabase/migrations/202612220001_termly_price_7000_send_money.sql` in the Supabase SQL Editor after the existing subscription migrations. It updates the plan and unpaid invoice amounts without deleting school or learner records.

Verify the recipient name and M-Pesa number against the active M-Pesa account before publication.
