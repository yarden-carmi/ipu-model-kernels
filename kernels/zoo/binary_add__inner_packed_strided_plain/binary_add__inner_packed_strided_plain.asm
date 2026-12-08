// Gather the strided view from the packed stored input.
{% set A = out0_d0 %}
{% set N = in0_d1 * in0_d2 %}
{% set W = (N + 127) // 128 %}
{% set aligned = N % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    INC LR3 128 ; SET LR14 CR0 ;;
    ADD LR10 LR3 LR3 ;;
    SET LR9 CR0 ; SET LR7 {{ cr.step if aligned else cr.batchsize }} ;;
{% if not aligned %}
    INC LR7 127 ;;
{% endif %}
setup_advance:
    BLT.S LR7 LR3 batch ;;
    DEC LR7 128 ; INC LR9 1 ; B setup_advance ;;
batch:
    SET LR15 CR0 ;;
row:
    SET LR4 LR14 ; SET LR5 CR0 ; SET LR6 LR15 ;;
origin_add:
    BEQ LR6 CR0 origin_normalize ;;
    ADD LR4 LR4 {{ cr.outbatches }} ; DEC LR6 1 ; B origin_add ;;
origin_normalize:
{% if aligned %}
    BLT.S LR4 LR3 origin_ready ;;
    DEC LR4 128 ; INC LR5 1 ; B origin_normalize ;;
{% else %}
    SET LR6 {{ cr.batchsize }} ;;
origin_loop:
    BLT.S LR4 LR6 origin_ready ;;
    SUB LR4 LR4 LR6 ; ADD LR5 LR5 LR9 ; B origin_loop ;;
{% endif %}
origin_ready:
    SET LR12 CR0 ; SET LR13 CR0 ;;
chunk:
    LD.MULT R1 LR1 {{ cr.in1 }} ; SET LR11 LR3 ;;
    INC LR1 1 ;;
element:
{% if not aligned %}
    SET LR7 LR4 ; SET LR8 LR5 ;;
locate:
    BLT.S LR7 LR3 load ;;
    DEC LR7 128 ; INC LR8 1 ; B locate ;;
load:
{% endif %}
{% if aligned %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.scalar }}.L ; INC LR13 1 ;;
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR12 {{ cr.scalar }}.L ; ADD LR5 LR5 LR9 ; INC LR4 {{ (out0_d0 * out0_d1) % 128 }} ;;
    INC LR11 1 ; INC LR12 1 ;;
{% else %}
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.scalar }}.L ;;
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR12 {{ cr.scalar }}.L ;;
    INC LR11 1 ; INC LR12 1 ; INC LR13 1 ;;
{% endif %}
    BEQ LR13 {{ cr.outwidth }} end_row ;;
    BEQ LR12 LR3 store_full ;;
next_element:
{% if aligned %}
    BLT.S LR4 LR3 normalized ;;
    DEC LR4 128 ; INC LR5 1 ; B normalized ;;
{% else %}
    ADD LR4 LR4 {{ cr.step }} ;;
normalize:
    BLT.S LR4 LR6 normalized ;;
    SUB LR4 LR4 LR6 ; ADD LR5 LR5 LR9 ; B normalize ;;
{% endif %}
normalized:
    BLT.S LR11 LR10 element ;;
    B chunk ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; SET LR12 CR0 ; B next_element ;;
end_row:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.outrows }} row ;;
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.outbatches }} batch ;;
    HALT ;;
