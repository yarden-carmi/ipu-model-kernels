{# binary_mul_col: out = cat([in2, in0 * in1_scalar_per_d1], d2).
   Layouts (of the stored tensors): in0 lanes=3 rows[0,2,1]; in1 lanes=1
   rows[0,2,3] (scalar c in lane c of R0); in2 lanes=3 rows[0,1,2] with
   view strides [_,128,768,_]: logical (d1,d2) sits at stored flat
   d1*128 + d2*768, i.e. physical row d1 + d1count*d2 - so copying channel
   c steps the source pointer by d1count rows.
   out0 lanes=3 rows[0,1,2]: physical row d1*out_d2 + d2.
   Slots execute LR -> LOAD -> MULT -> ACC -> AAQ -> COND, and COND reads
   at cycle start: pointers start one step early (out -1, in0 -1,
   in2 -d1count, scalar -1). One word per output row (MULT, ACC, store,
   load-ahead, steps, branch); last copy row and last channel peeled.
   The channel reset is folded into the peeled copy word (SUB of the
   precomputed source stride) and the mul word (counter reset), so no
   standalone reset words remain. #}
{% macro chan(last, s) %}
{% if in2_d2 >= 2 %}
lp{{s}}:  MULT.RC.VE LR0 CR1 0 LR0 {{cr.ds_full}}.L {{cr.qf_in2}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.ds_full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ; LD.MULT.CYCLIC LR2 {{cr.in2}} LR0 ; INC LR2 {{in2_d1}} ; INC LR4 1 ; INC LR5 1 ; BLT.S LR5 {{cr.copy_limit}} lp{{s}} ;;
{% else %}
lp{{s}}:
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.ds_full}}.L {{cr.qf_in2}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.ds_full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ; LD.MULT.CYCLIC LR3 {{cr.in0}} LR0 ; INC LR3 1 ; INC LR4 1 ; SUB LR2 LR2 {{cr.src_reset}} ;;
{% if last %}
    MULT.RC.VE LR0 LR1 0 LR0 {{cr.ds_full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.ds_full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ; INC LR4 1 ; INC LR1 1 ;;
{% else %}
    MULT.RC.VE LR0 LR1 0 LR0 {{cr.ds_full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.ds_full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ; LD.MULT.CYCLIC LR2 {{cr.in2}} LR0 ; INC LR4 1 ; INC LR1 1 ; SET LR5 CR0 ; BLT.S LR1 {{cr.chan_limit}} lpm ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR0 {{cr.in1}} ;;
    DEC LR1 1 ; DEC LR2 {{in2_d1}} ; DEC LR3 1 ;;
    DEC LR4 1 ; LD.MULT.CYCLIC LR2 {{cr.in2}} LR0 ; {% if in2_d2 >= 2 %}INC LR2 {{in2_d1}} ; {% endif %};;
{% if out0_d1 >= 2 %}
    {{ chan(false, "m") }}
{% endif %}
    {{ chan(true, "l") }}
    HALT ;;
