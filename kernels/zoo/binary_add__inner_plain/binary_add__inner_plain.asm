{# binary_add_none: out0[...,0] = in2, out0[...,1] = in0 + in1 (stack of two).
   All tensors lanes=3 (d3 along the 128 lanes, ds tail mask). Row orders:
   in0/in1 rows=[0,2,1], in2 rows=[0,1,2], out0 rows=[4,0,1,2].
   Phase 1 copies in2 rows sequentially into out0's d4=0 block (same row order),
   one word per row, loading one row ahead. Phase 2 adds in0+in1 into the d4=1
   block: fast path when d0=d2=1 (both orders then agree on d1), else nested
   (d0,d1,d2) loops striding the in0/in1 pointer (+d1 per d2 step,
   -((d2-1)*d1 - 1) per d1 step, +1 per d0 step). #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR9 {{ cr.rows }} ;;
    DEC LR9 1 ; DEC LR4 1 ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
copy_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR1 1 ; INC LR5 1 ; BLT.S LR5 LR9 copy_loop ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
{% if in0_d0 == 1 and in0_d2 == 1 %}
    SET LR1 CR0 ; SET LR5 CR0 ; SET LR4 {{ cr.rows }} ;;
    SET LR9 {{ cr.d1lim }} ;;
    DEC LR9 1 ; DEC LR4 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
add_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR1 1 ; INC LR5 1 ; BLT.S LR5 LR9 add_loop ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    HALT ;;
{% else %}
    SET LR1 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR4 {{ cr.rows }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
add_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR8 1 ; INC LR4 1 ;;
    BLT.S LR8 {{ cr.d2lim }} c_next ;;
    SET LR8 CR0 ;;
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.d1lim }} b_next ;;
    SET LR7 CR0 ;;
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.d0lim }} a_next ;;
    HALT ;;
c_next:
    ADD LR1 LR1 {{ cr.d1lim }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; B add_loop ;;
b_next:
    SUB LR1 LR1 {{ cr.jump_b }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; B add_loop ;;
a_next:
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; B add_loop ;;
{% endif %}
