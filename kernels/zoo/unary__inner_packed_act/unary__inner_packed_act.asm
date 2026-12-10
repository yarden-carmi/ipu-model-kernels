{% set groups = in0_d2 // 8 %}
{% if in0_d3 == 8 %}
{% set nsub = 1 %}
{% set spr = 8 %}
{% macro slot(last_in_sub, tail_branch, first_chan) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 0{% if last_in_sub %} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %}{% if first_chan %} ; SUB LR1 LR7 {{ cr.d1_stride }} ; INC LR7 1{% endif %} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; ADD LR1 LR1 {{ cr.d1_stride }}{% if last_in_sub %} ; SET LR10 {{ cr.reshape_lo }} ; SET LR11 {{ cr.reshape_hi }}{% else %} ; ADDBI LRD10 8{% endif %} ;;
{% endmacro %}
{% else %}
{% set spr = 128 // in0_d3 %}
{% set nsub = (8 * in0_d3 + 127) // 128 %}
{% macro slot(last_in_sub, tail_branch, first_chan) %}
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST{% if last_in_sub %} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %}{% if first_chan %} ; SUB LR1 LR7 {{ cr.d1_stride }} ; INC LR7 1{% endif %} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; ADD LR1 LR1 {{ cr.d1_stride }}{% if last_in_sub %} ; SET LR9 CR0{% else %} ; ADD LR9 LR9 {{ cr.d3_val }}{% endif %}{% if tail_branch == "group" %} ; INC LR5 1 ; BLT.S LR5 {{ cr.groups_limit }} group{% elif tail_branch == "channel" %} ; INC LR4 1 ; BLT.S LR4 {{ cr.channels_limit }} channel{% endif %} ;;
{% endmacro %}
{% endif %}
{% macro body(chan_last, first_chan) %}
{% for r in range(nsub) %}
{% for s in range(spr) %}
    {{ slot(s == spr - 1, ("channel" if (chan_last and r == nsub - 1 and s == spr - 1) else ("group" if (not chan_last and groups > 32 and r == nsub - 1 and s == spr - 1) else "none")), first_chan and r == 0 and s == 0) }}
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR1 CR0 ;;
    SET LR9 CR0 ; SET LR3 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.reshape_lo }} ; SET LR11 {{ cr.reshape_hi }} ;;
    SET LR12 {{ cr.reshape_lo }} ; SET LR13 {{ cr.reshape_hi }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
batch:
    SET LR7 LR8 ; SET LR4 CR0 ;;
channel:
{% if groups > 32 %}
    SUB LR1 LR7 {{ cr.d1_stride }} ; INC LR7 1 ; SET LR5 CR0 ;;
{% endif %}
{% if groups <= 32 %}
{% for g in range(groups) %}
    {{ body(g == groups - 1, g == 0) }}
{% endfor %}
{% if in0_d3 == 8 %}
    INC LR4 1 ; BLT.S LR4 {{ cr.channels_limit }} channel ;;
{% endif %}
{% else %}
group:
    {{ body(false, false) }}
{% if in0_d3 == 8 %}
    INC LR5 1 ; BLT.S LR5 {{ cr.groups_limit }} group ;;
{% endif %}
    INC LR4 1 ; BLT.S LR4 {{ cr.channels_limit }} channel ;;
{% endif %}
    ADD LR8 LR8 {{ cr.batch_stride }} ; INC LR3 1 ; BLT.S LR3 {{ cr.batches_limit }} batch ;;
    HALT ;;
