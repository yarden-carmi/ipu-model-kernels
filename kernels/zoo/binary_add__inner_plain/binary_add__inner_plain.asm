{% if out0_d2 % 128 != 0 and out0_d0 * out0_d1 == 1 and (out0_d2 + 127) // 128 <= 32 %}
{% macro short_row(mask, last) %}
    MULT.VE LR0 CR1 0 LR0 {{mask}} {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{mask}} {{cr.qf_in1}}.L ; ACC.ADD ; INC LR4 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{mask}} {{cr.qf_out0}}.L {{cr.out0}} LR4 {% if not last %}; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}}{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{cr.in0}} ; DEC LR4 1 ;;
{% for i in range((out0_d2 + 127) // 128) %}
    {{ short_row(cr.tail ~ '.L' if loop.last else 'CR15.L', loop.last) }}
{% endfor %}
    HALT ;;
{% elif out0_d2 % 128 == 0 and out0_d0 == 1 %}
{% macro fast(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{cr.qf_in1}}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR15.L {{cr.qf_out0}}.L {{cr.out0}} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR1 {{cr.penultimate}} loop{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
{% if out0_d1 * out0_d2 // 128 > 1 %}
loop:
    {{fast(true)}}
{% endif %}
    {{fast(false)}}
    HALT ;;
{% else %}
{% macro add(mask) %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.VE LR0 CR1 0 LR0 {{mask}} {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{mask}} {{cr.qf_in1}}.L ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{mask}} {{cr.qf_out0}}.L {{cr.out0}} LR4 ; INC LR4 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ;;
outer:
{% if (out0_d2 + 127) // 128 > 1 %}
    SET LR3 {{cr.blocks}} ;;
    DEC LR3 2 ;;
inner:
    {{add('CR15.L')}}
    DEC LR3 1 ; BLT.S CR0 LR3 inner ;;
{% endif %}
    {{add(cr.tail ~ '.L')}}
    INC LR5 1 ; BLT.S LR5 {{cr.rows}} outer ;;
    HALT ;;
{% endif %}
