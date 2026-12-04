{% set chunks = (k + 127) // 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR11 125 ; INC LR12 127 ; SET LR13 CR0 ;;
    INC LR13 128 ; DEC LR2 1 ;;
channel:
    SET LR3 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
row:
    LD.MULT.CYCLIC LR1 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR5 LR1 ; SUB LR4 LR8 {{ cr.spatialrows }} ;;
{% for j in range(chunks) %}
    LD.MULT R0 LR5 {{ cr.w }} ; INC LR5 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.spatialrows }} ;;
chunk_{{ j }}:
    MULT.RC.VE LR9 LR7 0 LR0 {{ cr.pixelsds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.spatialrows }} ; INC LR7 1 ; BLT.S LR7 LR11 chunk_{{ j }} ;;
    MULT.RC.VE LR9 LR12 0 LR0 {{ cr.pixelsds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pixelsds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ; INC LR9 32 ;;
    BLT.S LR9 LR13 next_row ;;
    SET LR9 CR0 ; INC LR8 1 ;;
next_row:
    BLT.S LR3 {{ cr.rows }} row ;;
    INC LR1 {{ chunks + 1 }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.n }} channel ;;
    HALT ;;
