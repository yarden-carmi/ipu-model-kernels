{# Gather a column of in0 directly into the accumulator, then add the
   already transposed in1 row. #}
plane:
    SET LR4 LR12 ; SET LR5 CR0 ; SET LR9 CR0 ;;
column:
    SET LR6 CR0 ; SET LR14 LR4 ;;
block:
    SET LR3 CR0 ; SET LR11 LR8 ; SET LR1 LR14 ;;
    SET LR15 {{ cr.block_len }} ;;
{% if out0_d1 > 128 %}
    BLT.S LR6 {{ cr.last_block }} gather_setup ;;
    SET LR15 {{ cr.last_len }} ;;
{% endif %}
gather_setup:
    DEC LR15 1 ;;
gather:
    LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR11 LR11 LR13 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; ADD LR1 LR1 {{ cr.src_stride }} ; INC LR3 1 ; BLT.S LR3 LR15 gather ;;
    SET LR14 LR1 ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
{% if out0_d1 > 128 %}
    BGE.S LR6 {{ cr.last_block }} last_store ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR3 LR2 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; INC LR6 1 ; BEQ LR0 LR0 block ;;
last_store:
{% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR3 LR2 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ;;
    INC LR5 1 ; ADD LR9 LR9 LR13 ;;
    BLT.S LR5 {{ cr.out0_d2 }} next_column ;;
    ADD LR12 LR12 {{ cr.plane_rows }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.out0_d0 }} plane ;;
    HALT ;;
next_column:
    BGE.S LR9 CR0 column ;;
    SET LR9 CR0 ; INC LR4 1 ; BEQ LR0 LR0 column ;;
