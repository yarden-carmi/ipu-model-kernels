{% if in0_d2 % 128 == 0 and out0_d2 % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
    SET LR6 LR13 ;;
    DEC LR6 1 ;;
batch_fast:
    SET LR4 CR0 ; SET LR5 LR14 ; SET LR15 {{ cr.dims }}.H ;;
origin_fast:
    BLT.S LR5 {{ cr.span }}.L row_fast ;;
    SUB LR5 LR5 {{ cr.span }}.L ; INC LR4 1 ; B origin_fast ;;
row_fast:
    SET LR12 {{ cr.out0_d2 }} ; SET LR9 LR4 ; SET LR10 LR5 ;;
initial_index_fast:
    BEQ LR9 CR0 initial_divide_fast ;;
    ADD LR10 LR10 {{ cr.span }}.L ; DEC LR9 1 ; B initial_index_fast ;;
initial_divide_fast:
    SET LR9 LR10 ; SET LR10 CR0 ;;
initial_chunk_fast:
    BLT.S LR9 LR13 chunk_fast ;;
    INC LR10 1 ; DEC LR9 128 ; B initial_chunk_fast ;;
chunk_fast:
    SET LR2 CR0 ; LD.MULT R1 LR3 {{ cr.in1 }} ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
gather_fast:
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; ADD LR10 LR10 {{ cr.step_row }}.L ; BLT.S LR9 {{ cr.step_lane }}.L no_wrap_fast ;;
    DEC LR9 {{ 128 - (out0_d0 * out0_d1) % 128 }} ; INC LR10 1 ; INC LR2 1 ; LD.MULT R0 LR10 {{ cr.in0 }} ; BLT.S LR2 LR6 gather_fast ;;
    B done_fast ;;
no_wrap_fast:
    ADD LR9 LR9 {{ cr.step_row }}.H ; INC LR2 1 ; LD.MULT R0 LR10 {{ cr.in0 }} ; BLT.S LR2 LR6 gather_fast ;;
done_fast:
    MULT.VE LR13 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ; DEC LR12 128 ;;
    BNE LR12 CR0 chunk_fast ;;
    DEC LR15 1 ; ADD LR5 LR5 {{ cr.dims }}.L ;;
    BNE LR15 CR0 origin_fast ;;
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.dims }}.L batch_fast ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ; INC LR13 128 ;;
    DEC LR3 1 ;;
batch:
    SET LR4 CR0 ; SET LR5 LR14 ; SET LR15 {{ cr.dims }}.H ;;
origin:
    BLT.S LR5 {{ cr.span }}.L row ;;
    SUB LR5 LR5 {{ cr.span }}.L ; ADD LR4 LR4 {{ cr.span }}.H ; B origin ;;
row:
    SET LR6 LR4 ; SET LR7 LR5 ; SET LR12 {{ cr.out0_d2 }} ;;
chunk:
    LD.MULT R1 LR3 {{ cr.in1 }} ; INC LR3 1 ; SET LR11 LR13 ;;
gather:
    BLT.S LR7 {{ cr.span }}.L locate ;;
    SUB LR7 LR7 {{ cr.span }}.L ; ADD LR6 LR6 {{ cr.span }}.H ;;
locate:
    SET LR9 LR7 ; SET LR10 LR6 ;;
lane:
{% if in0_d2 <= 4096 %}
{% for n in range((in0_d2 - 1) // 128) %}
    BLT.S LR9 LR13 load ;;
    DEC LR9 128 ; INC LR10 1 ;;
{% endfor %}
{% else %}
    BLT.S LR9 LR13 load ;;
    DEC LR9 128 ; INC LR10 1 ; B lane ;;
{% endif %}
load:
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ;;
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; ADD LR6 LR6 {{ cr.step_row }} ; ADD LR7 LR7 {{ cr.step_lane }} ; DEC LR12 1 ;;
    INC LR2 1 ; INC LR11 1 ;;
    BNE LR2 LR13 advance ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR2 CR0 ;;
advance:
    BEQ LR12 CR0 end_row ;;
    ADD LR8 LR13 LR13 ;;
    BLT.S LR11 LR8 gather ;;
    B chunk ;;
end_row:
    DEC LR15 1 ; ADD LR5 LR5 {{ cr.dims }}.L ;;
    BNE LR15 CR0 origin ;;
    BEQ LR2 CR0 next_batch ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR2 CR0 ;;
next_batch:
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.dims }}.L batch ;;
    HALT ;;
{% endif %}
