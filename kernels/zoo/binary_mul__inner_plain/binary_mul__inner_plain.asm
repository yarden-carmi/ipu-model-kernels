{# out[d0][d3][d1][c2] lane j = in[d0][d1][128*c2+j][d3] * 0.125.
   One input row (d0,d1,d2,c3) per word in R0; ACC.RESHAPE moves lane k = d3 % 128 of that row into lane j of R_ACC.
   LD and ACC read LRs after the same word's writes: the load is at LR1 after its ADD, the lane j after its ADDBI.
   A job is one output row: n = min(d2 - 128*c2, 128) input rows. Its first trip (row 0) has no ADDBI; loop trips
   (LR5 from 1 to LR14) take rows 1.. ; the tail takes the last row and stores. Chunk 1 continues the pointer chunk 0 left. #}
{% macro job(p, dsh, first) %}
{% if first %}
{{ p }}_s:
    SUB LR1 LR2 {{ cr.ch3 }} ; SET LR12 CR0 ; SET LR13 CR0 ;;
{{ p }}_a:
    LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR1 LR1 {{ cr.ch3 }} ; SET LR5 CR0 ; SET LR14 {{ cr.L0 }} ;;
{% else %}
{{ p }}_s:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR5 CR0 ;;
{{ p }}_a:
    LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR1 LR1 {{ cr.ch3 }} ; SET LR14 {{ cr.Q1 }} ;;
{% endif %}
{{ p }}_f:
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 7 ; LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR1 LR1 {{ cr.ch3 }} ; INC LR5 1 ;;
{{ p }}_loop:
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 7 ; LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR1 LR1 {{ cr.ch3 }} ; ADDBI LRD12 1 ; INC LR5 1 ; BLT.S LR5 LR14 {{ p }}_loop ;;
{{ p }}_tail:
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 7 ; ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.{{ dsh }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; ADDBI LRD12 1 ;;
{% endmacro %}
    SET LR9 CR0 ; SET LR7 CR0 ; SET LR4 CR11 ;;
    DEC LR9 1 ; INC LR4 1 ;;
d0_top:
    SET LR3 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
d3_top:
    ADD LR2 LR7 LR3 ; SET LR6 CR0 ;;
{{ job('jobzero', 'L', true) }}
    BLT.S LR4 CR0 d1_next ;;
{{ job('jobone', 'H', false) }}
d1_next:
    ADD LR2 LR2 CR9 ; INC LR6 1 ; BLT.S LR6 CR12 jobzero_s ;;
    ADDBI LRD10 1 ; DEC LR15 1 ; INC LR8 1 ;;
    BNE LR15 CR0 d3_cont ;;
    SET LR10 CR0 ; SET LR11 CR0 ; INC LR15 128 ;;
    INC LR3 1 ;;
d3_cont:
    BLT.S LR8 CR13 d3_top ;;
    ADD LR7 LR7 CR14 ; BLT.S LR7 CR15 d0_top ;;
    HALT ;;
