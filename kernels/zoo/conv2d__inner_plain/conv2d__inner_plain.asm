{% set blocks = (s0_cout + 127) // 128 %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.full ~ '.H' %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endmacro %}

    INC LR10 {{ blocks }} ;;
class_row:
    LD.MULT R0 LR2 {{ cr.position }} ; DEC LR10 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_position }}.L ; ACC.ADD.FIRST ;;
{% if s0_cout % 128 and blocks > 1 %}
    BEQ LR10 CR0 class_tail ;;
{% endif %}
    {{ store(tail if blocks == 1 else full) }}
    BLT.S CR0 LR10 class_row ;;
{% if s0_cout % 128 and blocks > 1 %}
    B image_y ;;
class_tail:
    {{ store(tail) }}
{% endif %}

image_y:
    SET LR6 LR5 ; SET LR7 CR0 ; SET LR8 CR0 ;;
image_x:
    SET LR1 CR0 ; SET LR10 CR0 ;;
    INC LR10 {{ blocks }} ;;
block:
    LD.MULT.CYCLIC LR1 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_weights }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.weights }} LR0 ; INC LR1 1 ; SET LR3 LR6 ; SET LR4 CR0 ;;
channel:
    SET LR11 LR3 ; SET LR12 CR0 ;;
tap_row:
    LD.MULT R0 LR11 {{ cr.in0 }} ; SUB LR14 LR8 CR1 ; INC LR12 1 ;;
{% for x in range(s0_kw) %}
    MULT.RC.VE LR0 LR14 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR1 {{ cr.weights }} LR0 ; INC LR1 1 ; INC LR14 1 {% if loop.last %}; ADD LR11 LR11 {{ cr.pitch }} ; BLT.S LR12 LR15 tap_row{% endif %} ;;
{% endfor %}
    ADD LR3 LR3 {{ cr.plane }} ; INC LR4 1 ;;
    BLT.S LR4 LR13 channel ;;
    LD.MULT R0 LR2 {{ cr.position }} ; DEC LR10 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_position }}.L ; ACC.ADD ;;
{% if s0_cout % 128 and blocks > 1 %}
    BEQ LR10 CR0 block_tail ;;
{% endif %}
    {{ store(tail if blocks == 1 else full) }}
    BLT.S CR0 LR10 block ;;
{% if s0_cout % 128 and blocks > 1 %}
    B next_x ;;
block_tail:
    {{ store(tail) }}
{% endif %}
next_x:
    INC LR7 {{ s0_stride }} ; INC LR8 {{ s0_stride }} ;;
    BGE.S LR7 {{ cr.limits }}.L next_y ;;
    BLT.S LR8 {{ cr.limits }}.H image_x ;;
    SET LR8 CR0 ; INC LR6 1 ; B image_x ;;
next_y:
    ADD LR5 LR5 {{ cr.y_step }} ;;
    BLT.S LR5 {{ cr.y_limit }} image_y ;;
    HALT ;;
