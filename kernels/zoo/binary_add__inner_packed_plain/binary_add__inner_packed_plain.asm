{% set group_rows = (256 * in0_d2 + 127) // 128 %}
{% set full_rows = (in0_d1 // 256) * group_rows %}
{% set remaining = (in0_d1 % 256) * in0_d2 %}
{% set active_full = remaining // 128 %}
{% set partial = remaining % 128 %}
{% set zero_rows = (group_rows - (remaining + 127) // 128) if in0_d1 % 256 else 0 %}
{% macro row(ds, label='', limit='') %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR2 {{ cr.operand }} ; SET LR3 LR2 ;;
    MULT.VE LR1 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT R0 LR2 {{ cr.in0 }} {% if label %}; BLT.S LR3 {{ limit }} {{ label }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% if full_rows %}
full_loop:
    {{ row('CR15.L', 'full_loop', cr.full_end) }}
{% endif %}
{% if active_full %}
active_loop:
    {{ row('CR15.L', 'active_loop', cr.active_end) }}
{% endif %}
{% if partial %}
    {{ row(cr.out_tail ~ '.L') }}
{% endif %}
{% if zero_rows %}
zero_loop:
    {{ row(cr.zero_ds ~ '.L', 'zero_loop', cr.last_row) }}
{% endif %}
    HALT ;;
