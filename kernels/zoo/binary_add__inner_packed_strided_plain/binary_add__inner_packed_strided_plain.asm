{% macro row(mask, last) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if last %}; HALT{% else %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.limit }} stream{% endif %} ;;
{% endmacro %}
{% if out0_d0 == 4 and out0_d1 == 64 and out0_d2 == 192 %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ;;
batch:
    SET LR5 CR0 ;;
input_row:
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR6 LR4 ; SET LR7 CR0 ;;
element:
    MULT.EE LR6 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR7 1 ;;
    ADD LR6 LR6 LR15 ; INC LR2 1 ; BLT.S LR7 {{ cr.thirtytwo }} element ;;
    INC LR5 1 ; BLT.S LR2 {{ cr.hundredtwentyeight }} input_row ;;
    LD.MULT R0 LR3 {{ cr.in1 }} ; SET LR2 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    BLT.S LR5 LR14 input_row ; INC LR1 1 ;;
    INC LR4 1 ;;
    BLT.S LR4 LR15 batch ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minusone }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
{% if out0_d1 * out0_d2 > 128 %}
stream:
    {{ row('CR15.L', false) }}
{% endif %}
    {{ row(cr.tail ~ '.L', true) }}
{% endif %}
