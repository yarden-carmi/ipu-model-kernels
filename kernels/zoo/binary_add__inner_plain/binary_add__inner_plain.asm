    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR0 ;;
    SET LR0 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.tail }}.H {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.scalar }} ; INC LR3 128 ;;
{% macro row(mask, branch=false) %}
    MULT.EE LR3 {{ cr.three }} 0 LR0 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 {% if branch %}; BLT.S LR1 {{ cr.limit }} outer{% endif %} ;;
{% endmacro %}
{% if (out0_d3 + 127) // 128 <= 32 %}
outer:
{% for i in range((out0_d3 + 127) // 128) %}
    {{ row(cr.tail ~ ('.L' if i == (out0_d3 + 127) // 128 - 1 else '.H'), i == (out0_d3 + 127) // 128 - 1) }}
{% endfor %}
{% else %}
outer:
    SET LR2 CR0 ;;
chunk:
    INC LR2 1 ;;
    BEQ LR2 {{ cr.blocks }} tail ;;
    {{ row(cr.tail ~ '.H') }}
    B chunk ;;
tail:
    {{ row(cr.tail ~ '.L') }}
    BLT.S LR1 {{ cr.limit }} outer ;;
{% endif %}
    HALT ;;
