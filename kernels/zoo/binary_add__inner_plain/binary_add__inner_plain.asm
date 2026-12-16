{% macro row() %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ;;
{% endmacro %}
{% macro zero() %}
    ACTIVATE.QUANTIZE identity {{ cr.zero_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR3 1 ;;
plane:
{% if in0_d2 // 9 > 0 %}
    SET LR5 CR0 ;;
group:
{% for i in range(9) %}
{% for j in range((in0_d3 + 127) // 128) %}{{ row() }}{% endfor %}
{% endfor %}
{% for i in range(((9 * out0_d3 + 2047) // 2048) * 16 - 9 * ((out0_d3 + 127) // 128)) %}{{ zero() }}{% endfor %}
    INC LR5 1 ; BLT.S LR5 {{ cr.groups }} group ;;
{% endif %}
{% for i in range(in0_d2 % 9) %}
{% for j in range((in0_d3 + 127) // 128) %}{{ row() }}{% endfor %}
{% endfor %}
{% if in0_d2 % 9 %}
{% for i in range(((9 * out0_d3 + 2047) // 2048) * 16 - (in0_d2 % 9) * ((in0_d3 + 127) // 128)) %}{{ zero() }}{% endfor %}
{% endif %}
    INC LR4 1 ; BLT.S LR4 {{ cr.planes }} plane ;;
    HALT ;;
