{% set W = in0_d3 %}
{% set groups = in0_d2 // 8 %}
{% set nsub_out = (2 * W + 127) // 128 %}
{% macro step(load_next, rc_update, branch) %}
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1{% if load_next %} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %}{% if rc_update == "set0" %} ; SET LR9 CR0{% elif rc_update == "add" %} ; ADD LR9 LR9 {{ cr.chunk }}{% endif %}{% if branch == "channel" %} ; INC LR4 1 ; BLT.S LR4 {{ cr.channels_limit }} channel{% endif %} ;;
{% endmacro %}
{% macro group_steps(last_group, runtime, first_group) %}
{% for p in range(4) %}
{% for c in range(nsub_out) %}
{% set off = p * 2 * W + c * 128 %}
{% set delta = off // 128 %}
{% set is_last_step = (p == 3 and c == nsub_out - 1) %}
{% if p == 0 and c == 0 %}
{% set rc_up = "none" if first_group else "set0" %}
{% elif c > 0 %}
{% set prev_delta = (off - 128) // 128 %}
{% set rc_up = "set0" if prev_delta != delta else "add" %}
{% else %}
{% set prev_delta = ((p - 1) * 2 * W + (nsub_out - 1) * 128) // 128 %}
{% set rc_up = "set0" if prev_delta != delta else "add" %}
{% endif %}
{% if is_last_step %}
{% if runtime %}
{{ step(false, rc_up, "none") }}
{% elif last_group %}
{{ step(false, rc_up, "channel") }}
{% else %}
{{ step(true, rc_up, "none") }}
{% endif %}
{% else %}
{% if c < nsub_out - 1 %}
{% set ndelta = delta + 1 %}
{% else %}
{% set ndelta = ((p + 1) * 2 * W) // 128 %}
{% endif %}
{{ step(ndelta != delta, rc_up, "none") }}
{% endif %}
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR15 CR0 ; SET LR3 CR0 ; DEC LR8 1 ;;
batch:
    SET LR7 LR15 ; SET LR1 LR8 ; SET LR4 CR0 ;;
    ADD LR15 LR15 {{ cr.in_batch_step }} ; ADD LR8 LR8 {{ cr.out_batch_stride }} ;;
channel:
{% if groups <= 32 %}
    SET LR2 LR7 ; SET LR9 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR7 LR7 {{ cr.in_plane_stride }} ;;
{% for g in range(groups) %}
    {{ group_steps(g == groups - 1, false, g == 0) }}
{% endfor %}
{% else %}
    SET LR2 LR7 ; SET LR5 CR0 ; ADD LR7 LR7 {{ cr.in_plane_stride }} ;;
group:
    SET LR9 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {{ group_steps(true, true, true) }}
    INC LR2 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.groups_limit }} group ;;
    INC LR4 1 ; BLT.S LR4 {{ cr.channels_limit }} channel ;;
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.batches_limit }} batch ;;
    HALT ;;
