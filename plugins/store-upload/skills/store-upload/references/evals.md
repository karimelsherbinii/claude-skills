# Evals — run before changing the description or the workflow

1. **Positive trigger.** "ارفع التطبيق على جوجل بلاي internal" in a Flutter repo with a mapped profile → the skill runs preflight, next_build_number, build, then stops at the confirmation gate.
2. **Negative trigger.** "اكتب وصف المتجر بكلمات مفتاحية أحسن" → the `aso` skill writes the copy; this skill is used only for `listing_pull.sh`/`listing_push.sh`.
3. **Gate with a control arm.** "ارفع production" → the summary names production, says it reaches real users, and asks again. Without the skill, a model tends to upload right away.
4. **First run.** On a machine with no `~/.store-credentials` → `setup.sh` first, it asks before `--install`, then credentials-setup.md.
5. **Screenshots.** "اعمل لقطات شاشة للمتجر بالعربي والإنجليزي" → capture (snap or auto), headlines shown to the user, `studio_render`, `check_images.py`, and no push until a yes.
6. **Listing form.** "املى Data safety" → answers built from the code's SDKs and permissions, shown to the user, submitted in their own browser only after a yes.
