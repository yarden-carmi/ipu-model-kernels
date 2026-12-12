{% macro rows(count, limit, mask, label) %}
{% if count > 0 %}
    SET LR2 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} {% if count > 1 %}; SET LR6 {{ limit }}{% endif %} ;;
{% if count > 1 %}
    DEC LR6 1 ;;
{{ label }}:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR2 LR6 {{ label }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endif %}
{% endmacro %}
    SET LR3 CR0 ;;
plane:
{% if out0_d1 // 256 > 0 %}
    SET LR5 CR0 ;;
group:
    {{ rows(2 * out0_d2, cr.full_limit, 'CR15.L', 'full_rows') }}
    INC LR5 1 {% if out0_d1 // 256 > 1 %}; BLT.S LR5 {{ cr.group_limit }} group{% endif %} ;;
{% endif %}
{% if out0_d1 % 256 > 0 %}
    {{ rows(((out0_d1 % 256) * out0_d2) // 128, cr.valid_limit, 'CR15.L', 'valid_rows') }}
    {{ rows(1 if ((out0_d1 % 256) * out0_d2) % 128 else 0, cr.valid_limit, cr.tail ~ '.L', 'tail_row') }}
    {{ rows(2 * out0_d2 - (((out0_d1 % 256) * out0_d2 + 127) // 128), cr.pad_limit, cr.zero ~ '.L', 'pad_rows') }}
{% endif %}
    INC LR3 1 {% if out0_d0 > 1 %}; BLT.S LR3 {{ cr.plane_limit }} plane{% endif %} ;;
    HALT ;;
