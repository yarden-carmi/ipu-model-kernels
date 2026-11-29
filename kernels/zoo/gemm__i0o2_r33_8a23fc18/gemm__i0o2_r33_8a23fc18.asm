{% macro mac(first, last) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 {% if not first %}; ADD LR3 LR3 {{ cr.batch }}{% endif %} {% if last %}; DEC LR7 1 ; BNE LR7 CR1 chunk{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    DEC LR5 1 ; SET LR10 {{ cr.batch }} ;;
batch_loop:
    SET LR8 CR0 ; SET LR11 {{ cr.pixels }} ;;
    DEC LR8 1 ;;
pixel:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 LR8 ; SET LR7 {{ cr.groups }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 LR9 ; INC LR2 1 ;;
{% for i in range(8) %}{{ mac(loop.first, loop.last) }}{% endfor %}
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR4 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR8 LR2 ; DEC LR11 1 ;;
    BNE LR11 CR0 pixel ;;
    INC LR9 1 ; DEC LR10 1 ; BNE LR10 CR1 batch_loop ;;
    HALT ;;
