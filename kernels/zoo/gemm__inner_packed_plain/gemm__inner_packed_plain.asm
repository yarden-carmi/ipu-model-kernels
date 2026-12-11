{# Broadcast each spatial input onto a vector of output channels. #}
{% macro loadw() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(first=false) %}MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR11 {{ cr.spatial }} ;;
    DEC LR5 1 ;;
{% if n <= 128 %}
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR4 CR0 ;;
    INC LR14 128 ; INC LR15 128 ;;
    INC LR15 128 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR14 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR15 ;;
{% endif %}
pixel:
    SET LR8 {{ cr.tiles }} ; SET LR4 CR0 ;;
{% if n <= 128 %}
    INC LR4 1 ;;
{% else %}
    DEC LR4 1 ;;
{% endif %}
tile:
{% if n <= 128 %}
    SET LR3 LR2 ; SET LR9 {{ cr.k }} ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% else %}
    SET LR3 LR2 ; SET LR9 {{ cr.k }} ; {{ loadw() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ loadw() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
channel:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    {{ loadw() }} ; ADD LR3 LR3 {{ cr.pitch }} ;;
    {{ mac() }} ; {{ loadw() }} ;;
    {{ mac() }} ; DEC LR9 1 ; BNE LR9 CR1 channel ;;
    DEC LR8 1 ; BEQ LR8 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;
    INC LR1 1 ; DEC LR11 1 ; BEQ LR11 CR1 next_batch ;;
    BLT.S LR1 {{ cr.packed_width }} pixel ;;
    SET LR1 CR0 ; INC LR2 1 ; B pixel ;;
next_batch:
    DEC LR10 1 ; BEQ LR10 CR1 finish ;;
    SET LR11 {{ cr.spatial }} ; SET LR1 CR0 ; INC LR6 {{ (in0_d2 + (128 // in0_d3 if in0_d3 <= 128 and in0_d2 % (128 // in0_d3) == 0 else 1) - 1) // (128 // in0_d3 if in0_d3 <= 128 and in0_d2 % (128 // in0_d3) == 0 else 1) }} ;;
    SET LR2 LR6 ; B pixel ;;
finish:
    HALT ;;
