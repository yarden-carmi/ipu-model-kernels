{# Convert each 128-lane input row into two 64-lane output rows. #}
{% macro copy(idx, ds, next=false) %}
    MULT.RC.VE {{idx}} CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 {% if next %}; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; INC LR1 1{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ;;
    INC LR5 64 ; DEC LR2 1 ; DEC LR1 1 ;;
pixel:
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; INC LR1 1 ;;
{% for chunk in range((in0_d1 + 127) // 128) %}
    {{copy('LR0', cr.tail if in0_d1 - chunk*128 < 64 else cr.full, in0_d1 - chunk*128 <= 64 and not loop.last)}}
{% if in0_d1 - chunk*128 > 64 %}
    {{copy('LR5', cr.tail if in0_d1 - chunk*128 < 128 else cr.full, not loop.last)}}
{% endif %}
{% endfor %}
    INC LR3 1 ; BLT.S LR3 {{cr.width}} pixel ;;
    HALT ;;
