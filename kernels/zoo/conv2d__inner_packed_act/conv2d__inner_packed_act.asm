{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set pack = 128 // in0_d3 %}
{% macro channel(loop=false) %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 {% if loop %}; ADD LR12 LR12 {{ cr.plane }} ; LD.MULT R0 LR12 {{ cr.in0 }} ; INC LR14 1 ; BLT.S LR14 {{ cr.count }} channels{% endif %} ;;
{% endmacro %}
{% macro store(mask) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
{% endmacro %}
    DEC LR3 1 ;;
oy:
    SET LR10 LR1 ; SET LR8 CR0 ; SET LR2 CR0 ;;
divide:
    BLT.S LR10 {{ cr.pack }} remainder ;;
    DEC LR10 {{ pack }} ; INC LR8 1 ; B divide ;;
remainder:
    SET LR11 CR0 ;;
lane:
    BEQ LR10 CR0 ox ;;
    INC LR11 {{ in0_d3 }} ; DEC LR10 1 ; B lane ;;
ox:
    SET LR4 CR0 ; SET LR5 CR0 ; ADD LR13 LR11 LR2 ;;
block:
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR12 LR8 ; SET LR14 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
channels:
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% if in0_d1 > 1 %}
    {{ channel(loop=true) }}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% endif %}
    {{ channel() }}
    LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; INC LR4 1 ; INC LR3 1 ;;
{% if out0_d1 % 128 %}
    BLT.S LR4 {{ cr.blocks }} full_store ;;
    {{ store(cr.tail ~ '.L') }}
    B next_pixel ;;
full_store:
{% endif %}
    {{ store(ds) }}
    BLT.S LR4 {{ cr.blocks }} block ;;
next_pixel:
    INC LR2 {{ s0_stride }} ; BLT.S LR2 {{ cr.ends }}.L ox ;;
    INC LR1 {{ s0_stride }} ; BLT.S LR1 {{ cr.ends }}.H oy ;;
    HALT ;;
