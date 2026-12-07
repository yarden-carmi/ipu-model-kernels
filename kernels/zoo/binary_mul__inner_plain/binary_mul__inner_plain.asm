{% macro part(src, dst, n, store, ds, load) %}
    SET LR8 {{ cr.seq0 }} ; SET LR9 {{ cr.seq1 }} {% if load %}; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 {% endif %} ;;
    SET LR10 {{ cr.seq0 }} ; SET LR11 {{ cr.seq1 }} ; ADDBI LRD8 {{ src - (8-n) }} ;;
    ADDBI LRD10 {{ dst - (8-n) }} ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 {{ 8-n }} {% if store %}; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1{% endif %} ;;
{% endmacro %}
{% macro group(count, final) %}
{% for row in range(count) %}
{% set ns = namespace(pos=0) %}
{% for step in range((in0_d3 + 7) // 8 + 1) %}
{% if ns.pos < in0_d3 %}
{% set dst = (row * in0_d3 + ns.pos) % 128 %}
{% set n = [8, in0_d3 - ns.pos, 128 - dst] | min %}
{% set end = row == count - 1 and ns.pos + n == in0_d3 %}
    {{ part(ns.pos, dst, n, dst + n == 128 or end, (cr.last if final else cr.group_tail) if end else cr.full, ns.pos == 0) }}
{% set ns.pos = ns.pos + n %}
{% endif %}
{% endfor %}
{% endfor %}
{% for extra in range((in0_d3 * 9 + 127) // 128 - (count * in0_d3 + 127) // 128) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR7 CR0 ;;
    SUB LR1 LR0 CR1 ; SUB LR6 LR0 CR1 ; SUB LR3 LR0 CR1 ;;
    INC LR7 127 ;;
scale:
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ;;
channel:
{% if in0_d2 > 9 %}
    SET LR5 CR0 ;;
group_loop:
    {{ group(9, false) }}
    INC LR5 1 ; BLT.S LR5 {{ cr.groups }} group_loop ;;
{% endif %}
    {{ group((in0_d2 - 1) % 9 + 1, true) }}
    INC LR2 1 ; BEQ LR2 {{ cr.inner_end }} done ;;
    INC.MODP2 LR4 CR1 7 ; BNE LR4 LR7 channel ;;
    B scale ;;
done:
    HALT ;;
