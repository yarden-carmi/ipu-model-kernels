{% set B = out0_d1 %}
{% set C = out0_d2 %}
{% set N = out0_d0 %}
{% set K = (B + 127) // 128 %}
// LR12 is the flattened starting position of the current view column.
    SET LR13 CR0 ; SET LR11 CR0 ; SET LR0 CR0 ;;
    SET LR1 CR0 ;;
batch:
    SET LR12 LR13 ; SET LR15 CR0 ;;
column:
    SET LR14 CR0 ;;
chunk:
    SET LR6 LR12 ; SET LR8 LR14 ;;
    BEQ LR8 CR0 chunk_offset_done ;;
chunk_offset:
    {% for i in range(N - 1) %}INC LR6 128 ;;{% endfor %}
    INC LR6 128 ; DEC LR8 1 ; BNE LR8 CR1 chunk_offset ;;
chunk_offset_done:
// Divide the flattened storage index by C and then by B.
    SET LR7 CR0 ;;
divide_c:
    SUB LR6 LR6 {{ cr.out0_d2 }} ; INC LR7 1 ; BGE.S LR6 {{ cr.out0_d2 }} divide_c ;;
divided_c:
    ADD LR6 LR6 {{ cr.out0_d2 }} ; DEC LR7 1 ;;
    SET LR8 CR0 ;;
divide_b:
    BLT.S LR7 {{ cr.out0_d1 }} divided_b ;;
    SUB LR7 LR7 {{ cr.out0_d1 }} ; INC LR8 1 ; B divide_b ;;
divided_b:
// Physical row = (batch*C + column)*K + channel/128.
    SET LR4 CR0 ;;
    BEQ LR8 CR0 batch_offset_done ;;
batch_offset:
    ADD LR4 LR4 {{ cr.wrap }} ; DEC LR8 1 ; BNE LR8 CR1 batch_offset ;;
batch_offset_done:
    SET LR8 CR0 ;;
    BEQ LR6 CR0 column_offset_done ;;
column_offset:
    INC LR4 {{ K }} ; INC LR8 1 ;;
    BLT.S LR8 LR6 column_offset ;;
column_offset_done:
    SET LR5 LR7 ;;
lane_block:
    BLT.S LR5 {{ cr.tail }}.H lane_ready ;;
    DEC LR5 128 ; INC LR4 1 ; B lane_block ;;
lane_ready:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
gather:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR10 1 ;;
    ADDBI LRD2 1 ;;
    {% if B % 128 %}SET LR8 CR0 ;; INC LR8 {{ K - 1 }} ;; BEQ LR14 LR8 tail_limit ;;{% endif %}
    BLT.S LR10 {{ cr.tail }}.H advance ;;
    B gathered ;;
    {% if B % 128 %}
tail_limit:
    SET LR8 CR0 ;; INC LR8 {{ B % 128 }} ;; BLT.S LR10 LR8 advance ;;
    B gathered ;;
    {% endif %}
advance:
    INC LR6 {{ N }} ; ADD LR4 LR4 {{ cr.rowstep }} ;;
    BLT.S LR6 {{ cr.out0_d2 }} gather ;;
    SUB LR6 LR6 {{ cr.out0_d2 }} ; SUB LR4 LR4 {{ cr.wrap }} ; INC LR7 1 ;;
    INC LR5 1 ;;
    BLT.S LR7 {{ cr.out0_d1 }} check_lane ;;
    SET LR7 CR0 ; SET LR5 CR0 ; ADD LR4 LR4 {{ cr.batchstep }} ; B gather ;;
check_lane:
    BLT.S LR5 {{ cr.tail }}.H gather ;;
    DEC LR5 128 ; INC LR4 1 ; B gather ;;
gathered:
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    {% if B % 128 %}SET LR8 CR0 ;; INC LR8 {{ K - 1 }} ;; BEQ LR14 LR8 store_tail ;;{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; B stored ;;
    {% if B % 128 %}
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
    {% endif %}
stored:
    INC LR11 1 ; INC LR14 1 ;;
    {% if K > 1 %}SET LR8 CR0 ;; INC LR8 {{ K }} ;; BLT.S LR14 LR8 chunk ;;{% endif %}
    ADD LR12 LR12 {{ cr.step }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.out0_d2 }} column ;;
    INC LR13 1 ; SET LR8 CR0 ;; INC LR8 {{ N }} ;;
    BLT.S LR13 LR8 batch ;;
    HALT ;;
