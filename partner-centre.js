(function(){
 const SUPABASE_URL="https://jtroizfsybwhjqyhvdyd.supabase.co";
 const SUPABASE_ANON_KEY="sb_publishable_aN0zmdalip6OqvVzSFIafw_qF3Rp1p0";
 const form=document.getElementById("partnerForm"),status=document.getElementById("formStatus");
 if(!form)return;
 form.addEventListener("submit",async e=>{
  e.preventDefault();status.textContent="Submitting your proposal…";
  const fd=new FormData(form),data=Object.fromEntries(fd.entries());
  const payload={organisation_name:data.organisation_name.trim(),organisation_type:data.organisation_type,contact_person:data.contact_person.trim(),email:data.email.trim(),phone:data.phone.trim(),interest:data.interest,proposal:data.proposal.trim(),status:"pending"};
  try{
   if(!window.supabase?.createClient)throw new Error("The secure submission service is not available. Please use the email or phone contact shown on this page.");
   const client=window.supabase.createClient(SUPABASE_URL,SUPABASE_ANON_KEY);
   const {error}=await client.from("jengaedu_partner_applications").insert(payload);
   if(error)throw error;
   form.reset();status.textContent="Thank you. Your proposal has been received for review. Submission does not mean approval or a confirmed partnership.";
  }catch(err){console.error(err);status.textContent="We could not submit this form. Please email shadrackkorir643@gmail.com or call 0718 134 443. If this is a database setup issue, apply the partner-centre SQL migration first.";}
 });
})();