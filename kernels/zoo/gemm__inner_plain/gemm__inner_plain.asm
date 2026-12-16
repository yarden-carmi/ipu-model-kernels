{# Pass 1: scratch[t] = sum_k x[k] * w[t*K+k] per 128-lane tile (x scalar from R0 lane LR3, weight row streamed through R_CYCLIC slot 0, one prefetch ahead). Pass 2: out[t] = scratch[t] * in1[t].
   Timing: an LR written in a word is read after the write by LD/MULT, so each pointer is kept one step behind (DEC before its first use). #}
{% macro mac(first=false) %}MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; DEC LR4 1 ;;
    SET LR10 {{ cr.tiles }} ; SET LR12 {{ cr.width }} ;;
    DEC LR12 2 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
tile:
    SET LR2 CR0 ; SET LR9 {{ cr.chunks }} ;;
    DEC LR2 1 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ; SET LR3 CR0 ;;
    SET LR7 LR12 ; DEC LR3 1 ;;
    {{ mac(true) }} ; BLT.S LR3 LR7 lane ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ; SET LR3 CR0 ;;
    SET LR7 LR12 ; DEC LR3 1 ; BNE LR9 CR0 lane ;;
    SET LR7 {{ cr.last }} ;;
    DEC LR7 1 ;;
lane:
    {{ mac() }} ; BLT.S LR3 LR7 lane ;;
    BNE LR9 CR0 chunk ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; DEC LR10 1 ;;
    BNE LR10 CR0 tile ;;
{# pass 2: out[t] = out[t] * in1[t] #}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR10 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
scale:
    LD.MULT R1 LR4 {{ cr.in1 }} ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.out0 }} LR0 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; DEC LR10 1 ;;
    BNE LR10 CR0 scale ;;
    HALT ;;
