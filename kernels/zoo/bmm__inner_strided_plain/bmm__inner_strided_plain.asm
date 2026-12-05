{# Timing used here: LOAD, AAQ and ACC/AGG read LRs after the LR writes of their word (so an INC in a
   word is seen by its own load or store); COND (BNE) reads LRs before the word's writes. #}
{# Phase 1: T(h, n) = in1[h, :, n] laid on lanes (h%2)*64 + k, zero elsewhere: one 128-lane row per (h, n).
   Each word: R0 = one-hot row n%128 (eye), R_CYCLIC = in1 row (h, k, n//128); AGG.SUM puts lane k. #}
    SET LR6 CR15 ; SET LR7 CR0 ;;
    INC LR7 128 ;;
{% macro phase1(tag, c) %}
{{ tag }}_S:
    LD.MULT R0 LR5 {{ cr.eye }} ; SET LR1 {{ c }} ; SET LR4 LR5 ; SET LR3 {{ cr.b }} ;;
    DEC LR1 2 ; SUB LR4 LR4 {{ cr.n }} ;;
{{ tag }}_Z:
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.outds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ; INC LR1 2 ; INC LR2 63 ;;
{{ tag }}_A:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.outds }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR6 {{ cr.outds }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ; INC LR1 2 ; INC LR6 1 ; DEC LR2 1 ; BNE LR2 CR1 {{ tag }}_A ;;
{{ tag }}_F:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.outds }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR6 {{ cr.outds }}.L ; ACTIVATE.QUANTIZE identity {{ cr.outds }}.L {{ cr.qf_in1 }}.L {{ cr.tscr }} LR4 ; INC LR6 1 ; ADD LR4 LR4 {{ cr.n }} ; DEC LR3 1 ; BNE LR3 CR1 {{ tag }}_Z ;;
{{ tag }}_N:
    INC LR5 1 ; DEC LR7 1 ; BNE LR7 CR1 {{ tag }}_S ;;
{% endmacro %}
{{ phase1('p1a', 'CR0') }}
    SET LR7 {{ cr.n }} ;;
    DEC LR7 128 ;;
{{ phase1('p1b', 'CR1') }}

{# Phase 2: out[h, i, n] (lanes i) = sum over the head's 64 features of in0 row (i, h//2) times T(h, n);
   one AGG.SUM word per output element, lane i. Store row = (h*n + n')*2 + c. #}
    SET LR4 CR0 ; SET LR11 CR0 ; SET LR13 {{ cr.b }} ;;
    DEC LR4 1 ; DEC LR15 1 ; SUB LR11 LR0 {{ cr.rs }} ;;
    SET LR1 CR1 ; SET LR12 CR0 ;;
h_head:
    SET LR14 {{ cr.n }} ;;
n_row:
    SET LR6 {{ cr.lane0 }} ; SET LR8 LR11 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.tscr }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR8 LR8 {{ cr.rs }} ; SET LR9 {{ cr.lane0 }} ; SET LR10 {{ cr.cntb }} ;;
chunk_a:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.outds }}.L ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR8 LR8 {{ cr.rs }} ; INC LR6 1 ; DEC LR9 1 ; BNE LR9 CR1 chunk_a ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.outds }}.L ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR8 LR8 {{ cr.rs }} ; INC LR6 1 ; INC LR15 1 ; ACTIVATE.QUANTIZE identity {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ;;
chunk_b:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.outds }}.L ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR8 LR8 {{ cr.rs }} ; INC LR6 1 ; DEC LR10 1 ; BNE LR10 CR1 chunk_b ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.outds }}.L ; INC LR6 1 ; INC LR15 1 ; ACTIVATE.QUANTIZE identity {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; DEC LR14 1 ; BNE LR14 CR1 n_row ;;
    ADD LR11 LR11 LR12 ; SUB LR12 LR1 LR12 ; DEC LR13 1 ; BNE LR13 CR1 h_head ;;
    HALT ;;
