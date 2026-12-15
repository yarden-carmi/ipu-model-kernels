{# The strided view turns each stored row into a vector of pixels. #}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR13 CR0 ;;
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    DEC LR5 1 ; SET LR8 {{ cr.n }} ;;
channel:
    SET LR10 CR0 ; SET LR12 {{ cr.groups }} ; SET LR3 CR0 ;;
{% if in0_d2 <= 32 %}
    INC LR3 64 ;;
{% endif %}
tile:
    SET LR4 LR13 ; SUB LR2 LR10 {{ cr.row_step }} ;;
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR9 {{ cr.chunks }} ;;
chunk:
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
    ADD LR2 LR2 {{ cr.row_step }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if k % 128 %}
    SET LR7 CR0 ;;
    INC LR7 {{ (k - 2) % 128 }} ;;
{% if in0_d2 <= 32 %}
    INC LR7 1 ;;
{% endif %}
    BEQ LR9 CR1 tail_chunk ;;
{% endif %}
    SET LR7 CR0 ;;
    INC LR7 126 ;;
{% if in0_d2 <= 32 %}
    INC LR7 1 ;;
{% endif %}
tap:
{% if in0_d2 <= 32 %}
    ADD LR14 LR2 CR1 ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR11 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ;;
    MULT.RC.VE LR3 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR2 LR2 {{ cr.row_step }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR6 LR7 tap ;;
{% else %}
    MULT.RC.VE LR3 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; ADD LR2 LR2 {{ cr.row_step }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR6 LR7 tap ;;
{% endif %}
    SUB LR2 LR2 {{ cr.row_step }} ; DEC LR9 1 ; BNE LR9 CR1 chunk ;;
{% if k % 128 %}
    B chunk_done ;;
tail_chunk:
{% if in0_d2 <= 32 %}
    ADD LR14 LR2 CR1 ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR11 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ;;
    MULT.RC.VE LR3 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR2 LR2 {{ cr.row_step }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR6 LR7 tail_chunk ;;
{% else %}
    MULT.RC.VE LR3 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; ADD LR2 LR2 {{ cr.row_step }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR6 LR7 tail_chunk ;;
{% endif %}
chunk_done:
{% endif %}
    DEC LR12 1 ; BEQ LR12 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% if in0_d2 <= 32 %}
    INC LR10 2 ; B tile ;;
{% else %}
    INC LR10 1 ; B tile ;;
{% endif %}
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ADD LR13 LR13 {{ cr.weight_stride }} ; DEC LR8 1 ; BNE LR8 CR1 channel ;;
    HALT ;;
