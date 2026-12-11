{# Generate a row of 3 from exp2(0), and keep it in R1. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    DEC LR2 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR2 ; INC LR2 1 ;;
{% endfor %}
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.scalar }} ; INC LR3 128 ;;
    MULT.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.scalar }} ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
{% set per = (4 * out0_d2 + 127) // 128 %}
{% set valid = 4 * out0_d2 %}
{% macro runrow(mask, loaded, prefetch) %}
{% if not loaded %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
{% if out0_d3 % 4 == 0 and per <= 32 %}
group:
{% for i in range(per) %}
    {{ runrow(cr.full_mask if i == (valid-1)//128 else ('CR15' if i < (valid-1)//128 else 'CR0'), i > 0, i + 1 < per) }}
{% endfor %}
    BLT.S LR1 {{ cr.row_limit }} group ;;
{% else %}
    SET LR6 CR0 ;;
plane:
{% if out0_d3 // 4 %}
    SET LR5 CR0 ;;
full_group:
{% if valid // 128 %}
    SET LR4 CR0 ;;
full_rows:
    {{ runrow('CR15', false, false) }}
    INC LR4 1 ;; 
    BLT.S LR4 {{ cr.full_whole }} full_rows ;;
{% endif %}
{% if valid % 128 %}
    {{ runrow(cr.full_mask, false, false) }}
{% endif %}
    INC LR5 1 ;;
    BLT.S LR5 LR9 full_group ;;
{% endif %}
{% if out0_d3 % 4 %}
{% set part = (out0_d3 % 4) * out0_d2 %}
{% if part // 128 %}
    SET LR4 CR0 ;;
partial_rows:
    {{ runrow('CR15', false, false) }}
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.partial_whole }} partial_rows ;;
{% endif %}
{% if part % 128 %}
    {{ runrow(cr.partial_mask, false, false) }}
{% endif %}
{% if per > (part + 127) // 128 %}
    SET LR4 CR0 ;;
zero_rows:
    {{ runrow(cr.zero_mask, false, false) }}
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.partial_zeros }} zero_rows ;;
{% endif %}
{% endif %}
    INC LR6 1 ;;
    BLT.S LR6 LR8 plane ;;
{% endif %}
    HALT ;;
