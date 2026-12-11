{# Each coefficient block covers two adjacent pixels in output order. #}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; DEC LR5 1 ;;
y_loop:
    SET LR12 CR0 ; SET LR13 LR10 ; SET LR14 CR0 ;;
pair:
    SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR4 1 ;;
block:
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; SET LR2 LR13 ;;
    SUB LR2 LR2 {{ cr.pitch }} ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.pitch }} ; SET LR3 CR1 ;;
{% if k > 1 %}
first_k:
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR14 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR14 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.pitch }} ; INC LR3 1 ; BLT.S LR3 {{ cr.lastk }} first_k ;;
{% endif %}
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR14 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR14 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ;;
    BEQ LR12 {{ cr.lastx }} single_pixel ;;
    SET LR2 LR13 ; SET LR3 CR0 ; SET LR7 LR14 ;;
    INC LR7 1 ; SUB LR2 LR2 {{ cr.pitch }} ;;
    BNE LR7 LR15 second_k ;;
    SET LR7 CR0 ; INC LR2 1 ;;
second_k:
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.pitch }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; INC LR3 1 ; BLT.S LR3 {{ cr.lastk }} second_k ;;
    BLT.S LR6 {{ cr.lastblock }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.packed_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B next_pair ;;
single_pixel:
    ADD LR4 LR4 LR1 ;;
    BLT.S LR6 {{ cr.lastblock }} single_full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.single_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B next_pair ;;
single_full_store:
    SET LR7 CR0 ;;
    {% if n // 128 %}INC LR7 {{ n // 128 }} ;;{% endif %}
    BLT.S LR6 LR7 full_store ;;
    {% if n % 128 %}
    BNE LR6 LR7 single_zero_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.single_first }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR6 1 ; B block ;;
    {% endif %}
single_zero_store:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.single_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR6 1 ; B block ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR6 1 ; B block ;;
next_pair:
    INC LR12 2 ; INC LR14 2 ;;
    BLT.S LR14 LR15 no_wrap ;;
    SET LR14 CR0 ; INC LR13 1 ;;
no_wrap:
    BLT.S LR12 LR9 pair ;;
    ADD LR10 LR10 LR8 ; INC LR11 1 ; BLT.S LR11 {{ cr.lasty }} y_loop ;;
    HALT ;;
