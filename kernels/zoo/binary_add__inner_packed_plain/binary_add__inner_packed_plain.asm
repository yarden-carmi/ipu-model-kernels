{% macro block(count, mask, limit, label) %}
{% if count > 0 %}
    SET LR8 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if count > 1 %}
{{ label }}:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR8 1 ; BLT.S LR8 {{ limit }} {{ label }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endif %}
{% endmacro %}
{% macro zero_rows(count, limit) %}
{% if count > 0 %}
    SET LR8 CR0 ;;
{% if count > 1 %}
zero_loop:
    SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR8.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR8 1 ; BLT.S LR8 {{ limit }} zero_loop ;;
{% endif %}
    SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR8.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endif %}
{% endmacro %}
{% set fullgroups = out0_d1 // 128 %}
{% set rem = out0_d1 % 128 %}
{% set valid = rem * out0_d2 %}
    SET LR1 CR0 {% if out0_d0 > 1 %}; SET LR9 CR0{% endif %} ;;
{% if out0_d0 > 1 %}
outer:
{% endif %}
{% if fullgroups > 0 %}
{% if fullgroups > 1 %}
    SET LR10 CR0 ;;
group:
{% endif %}
    {{ block(out0_d2, 'CR15.L', 'LR5', 'full_rows') }}
{% if fullgroups > 1 %}
    INC LR10 1 ; BLT.S LR10 LR11 group ;;
{% endif %}
{% endif %}
{% if rem > 0 %}
    {{ block(valid // 128, 'CR15.L', 'LR6', 'valid_rows') }}
{% if valid % 128 %}
    {{ block(1, 'CR11.L', 'LR6', 'tail_row') }}
{% endif %}
    {{ zero_rows(out0_d2 - (valid + 127) // 128, 'LR7') }}
{% endif %}
{% if out0_d0 > 1 %}
    INC LR9 1 ; BLT.S LR9 LR13 outer ;;
{% endif %}
    HALT ;;
