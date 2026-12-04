{% set chunks = (k + 127) // 128 %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
batch:
    SET LR11 CR0 ; SET LR12 CR0 ;;
channel:
    SET LR13 CR0 ;;
tile:
    LD.MULT R1 LR12 {{ cr.w }} ; ADD LR4 LR8 LR13 ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR5 LR12 CR1 ;;
{% for j in range(chunks) %}
    LD.MULT R0 LR5 {{ cr.w }} ; SET LR3 CR0 ;;
    INC LR5 1 ; DEC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    ADD LR4 LR4 {{ cr.tiles }} ;;
{% set count = [128, k - j * 128] | min %}
{% if count > 1 %}
    SET LR6 CR0 ;;
    INC LR6 {{ count - 2 }} ;;
loop_{{ j }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR3 1 ;;
    ADD LR4 LR4 {{ cr.tiles }} ; BLT.S LR3 LR6 loop_{{ j }} ;;
{% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
{% endfor %}
    INC LR13 1 ;;
    BEQ LR13 {{ cr.tiles }} last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ;;
    SET LR12 LR5 ; INC LR11 1 ; SET LR6 CR0 ;;
    INC LR6 {{ n }} ;;
    BLT.S LR11 LR6 channel ;;
    ADD LR8 LR8 {{ cr.batchstride }} ; INC LR9 1 ; SET LR6 CR0 ;;
    INC LR6 {{ in0_d0 }} ;;
    BLT.S LR9 LR6 batch ;;
    HALT ;;
