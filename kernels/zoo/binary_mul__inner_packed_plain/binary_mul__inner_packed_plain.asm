{% macro affine(ds, next) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD {% if next %}; LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR10 1 {% endif %} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ ds }} {{ cr.qf_c1 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ ds }} {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR14 {{ cr.pixels }} ;;
    INC LR2 128 ; DEC LR11 1 ; DEC LR10 1 ;;
    SET LR3 LR2 ;;
    INC LR3 128 ;;
    DEC LR14 2 ;;
chunk:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c3 }} LR3 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR10 1 ;;
{% if in0_d2 > 1 %}
pixel:
{% for i in range((in0_d3 + 127) // 128) %}
    {{ affine(cr.tail ~ '.L' if loop.last else cr.active ~ '.L', true) }}
{% endfor %}
    INC LR12 1 ; BLT.S LR12 LR14 pixel ;;
{% endif %}
{% for i in range((in0_d3 + 127) // 128) %}
    {{ affine(cr.tail ~ '.L' if loop.last else cr.active ~ '.L', not loop.last) }}
{% endfor %}
    INC LR6 1 ; BLT.S LR6 {{ cr.blocks }} chunk ;;
    HALT ;;
