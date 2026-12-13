{% macro add(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.tail}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.tail}}.L {{cr.qf_in1}}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR1 {{cr.rows}} loop{% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
{% if out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) > 1 and out0_d2 % 128 == 0 %}
loop:
    {{add(true)}}
    {{add(false)}}
{% else %}
    {% if out0_d2 <= 128 %}
    {% if out0_d0 * out0_d1 > 1 %}
loop:
    {{add(true)}}
    {% endif %}
    {{add(false)}}
    {% else %}
    INC LR2 128 ;;
outer:
    SET LR3 {{cr.blocks}} ;;
full:
    LD.MULT R0 LR1 {{cr.in0}} ; DEC LR3 1 ;;
    LD.MULT R1 LR1 {{cr.in1}} ; BEQ LR3 CR0 tail ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{cr.qf_in1}}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR15.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ; BEQ LR0 CR0 full ;;
tail:
    MULT.VE LR0 CR1 0 LR0 {{cr.tail}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{cr.tail}}.L {{cr.qf_in1}}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ; BLT.S LR4 {{cr.last}} outer ;;
    {% endif %}
{% endif %}
{% if out0_d0 == 1 and out0_d2 % 128 == 0 and out0_d1 % 256 != 0 %}
    MULT.VE LR0 CR0 0 LR0 CR15.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
zero_padding:
    ACTIVATE.QUANTIZE identity {{cr.empty}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ; INC LR4 1 ; BLT.S LR4 {{cr.output_rows}} zero_padding ;;
{% endif %}
    HALT ;;
