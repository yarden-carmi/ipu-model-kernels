{% macro step(i) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    DEC LR10 1 ; SET LR9 {{ cr.rows }} ;;
row:
    SET LR8 {{ cr.blocks }} ; SET LR7 CR0 ;;
tile:
    SET LR4 LR7 ;;
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR5 {{ cr.chunk_count }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    SET LR6 LR1 ;;
chunk:
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% for i in range(32) %}
    {{ step(i*4) }}{{ step(i*4+1) }}{{ step(i*4+2) }}{{ step(i*4+3) }}
{% endfor %}
    DEC LR5 1 ; BEQ LR5 CR0 finish ;;
    INC LR6 1 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ; B chunk ;;
finish:
    INC LR10 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; ADD LR7 LR7 {{ cr.wstride }} ; DEC LR8 1 ; BNE LR8 CR0 tile ;;
    ADD LR1 LR1 {{ cr.chunks }} ; DEC LR9 1 ; BNE LR9 CR0 row ;;
    HALT ;;
