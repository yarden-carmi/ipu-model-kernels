    SET LR1 CR0 ; SET LR7 CR0 ;;
    DEC LR1 1 ;;
    SET LR12 CR0 ; SET LR14 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ;;
y_loop:
    SET LR13 CR0 ;;
x_loop:
    SET LR5 LR7 ; SET LR6 CR0 ;;
block_loop:
    LD.MULT R0 LR6 {{ cr.in1 }} ; SET LR2 CR0 ; SET LR0 LR5 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; ADDB LRD8 LR3 ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
{% if out0_d1 % 128 %}
    BLT.S LR6 {{ cr.lastblock }} prepare ;;
    SET LR15 {{ cr.remainder }} ;;
{% endif %}
prepare:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ;;
    ADD LR0 LR0 {{ cr.pitch }} ; DEC LR15 2 ;;
    BLT.S LR15 CR0 final_gather ;;
gather:
    MULT.RC.VE LR4 LR2 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ;;
    ADD LR0 LR0 {{ cr.pitch }} ; ADDBI LRD10 1 ; INC LR2 1 ; BLT.S LR2 LR15 gather ;;
final_gather:
    MULT.RC.VE LR4 LR2 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ;;
{% if out0_d1 % 128 %}
    BLT.S LR6 {{ cr.lastblock }} store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR6 1 ;;
    B stored ;;
store_full:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR6 1 ;;
{% if out0_d1 % 128 %}
stored:
{% endif %}
    ADD LR5 LR5 {{ cr.blockpitch }} ; BLT.S LR6 {{ cr.blocks }} block_loop ;;
    INC LR3 1 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.width }} x_loop ;;
    INC LR12 1 ; INC LR14 1 ;;
    BGE.S LR12 {{ cr.height }} finished ;;
    BLT.S LR14 {{ cr.pack }} y_loop ;;
    SET LR14 CR0 ; SET LR3 CR0 ; INC LR7 1 ;;
    BLT.S LR12 {{ cr.height }} y_loop ;;
finished:
    HALT ;;
