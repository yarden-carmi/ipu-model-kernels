    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ; DEC LR2 1 ;;
batch:
    SET LR5 CR0 ; SET LR6 {{ cr.m }} ;;
row:
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 {{ cr.nchunks }} ;;
column:
    {% if in0_d4 == 2 and in0_d3 <= 128 and k >= 4 and k % 2 == 0 %}
    ADD LR10 LR1 LR7 ; ADD LR11 LR0 LR5 ; SET LR12 {{ lr.pairs }} ;;
    SET LR4 CR0 ; SET LR8 CR0 ; SET LR13 {{ cr.lanes }} ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT R1 LR11 {{ cr.in0 }} ; INC LR11 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR8 ; DEC LR12 1 ;;
    MULT.RC.VE LR8 LR4 0 LR8 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR8 ; ADD LR10 LR10 {{ cr.nchunks }} ;;
pair_loop:
    MULT.RC.VE LR8 LR13 0 LR8 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR8 ; ADD LR10 LR10 {{ cr.nchunks }} ; INC LR4 1 ;;
    MULT.RC.VE LR8 LR4 0 LR8 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR8 ; ADD LR10 LR10 {{ cr.nchunks }} ; INC LR13 1 ; DEC LR12 1 ; BNE LR12 CR1 pair_loop ;;
    MULT.RC.VE LR8 LR13 0 LR8 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    {% else %}
    ADD LR10 LR1 LR7 ; ADD LR11 LR0 LR5 ; SET LR12 {{ lr.k }} ;;
    SET LR4 CR0 ; SET LR13 CR0 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR8 ;;
    MULT.RC.VE LR8 LR4 0 LR8 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR12 1 ; BEQ LR12 CR1 store ;;
reduce:
    INC LR13 1 ; INC LR11 {{ ((in0_d3 + 127) // 128) }} ; ADD LR10 LR10 {{ cr.nchunks }} ;;
    {% if in0_d4 > 1 %}
    BLT.S LR13 {{ cr.in0_d4 }} no_wrap ;;
    SET LR13 CR0 ; INC LR4 1 ; DEC LR11 {{ in0_d4 * ((in0_d3 + 127) // 128) }} ;;
    BLT.S LR4 {{ cr.lanes }} no_wrap ;;
    SET LR4 CR0 ; INC LR11 1 ;;
no_wrap:
    {% else %}
    INC LR4 1 ; DEC LR11 {{ ((in0_d3 + 127) // 128) }} ;;
    BLT.S LR4 {{ cr.lanes }} no_wrap ;;
    SET LR4 CR0 ; INC LR11 1 ;;
no_wrap:
    {% endif %}
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR8 ;;
    MULT.RC.VE LR8 LR4 0 LR8 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR12 1 ; BNE LR12 CR1 reduce ;;
    {% endif %}
store:
    {% if n % 128 %}
    BEQ LR9 CR1 tail ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR7 1 ; DEC LR9 1 ; BNE LR9 CR1 column ;;
    B row_done ;;
    {% if n % 128 %}
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% endif %}
row_done:
    INC LR5 {{ in0_d4 * ((in0_d3 + 127) // 128) }} ; DEC LR6 1 ; BNE LR6 CR1 row ;;
    ADD LR0 LR0 {{ cr.abatch }} ; ADD LR1 LR1 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 batch ;;
    HALT ;;
