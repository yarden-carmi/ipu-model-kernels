{% set chunks = (out0_d2 + 127) // 128 %}
{% set rows = out0_d0 * out0_d1 * chunks %}
{% set tail = 'CR15.L' if out0_d2 % 128 == 0 else cr.tail_ds ~ '.L' %}
{% macro row(ds, ahead, branch, halt, limit=cr.row_limit) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; {% if ahead %}INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; {% endif %}{% if branch %}BLT.S LR5 {{ limit }} group_loop ; {% endif %}{% if halt %}HALT{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.neg_one }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d2 % 128 == 0 %}
{% if rows > 1 %}
group_loop:
{{ row('CR15.L', true, true, false) }}
{% endif %}
{{ row(tail, false, false, true) }}
{% else %}
{% if out0_d0 * out0_d1 > 1 %}
group_loop:
{% for k in range(chunks) %}
{{ row(tail if k == chunks - 1 else 'CR15.L', true, k == chunks - 1, false, cr.group_limit) }}
{% endfor %}
{% endif %}
{% for k in range(chunks) %}
{{ row(tail if k == chunks - 1 else 'CR15.L', k < chunks - 1, false, k == chunks - 1) }}
{% endfor %}
{% endif %}
