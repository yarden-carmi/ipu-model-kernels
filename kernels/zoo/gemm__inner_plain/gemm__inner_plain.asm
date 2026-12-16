{# Pass 1: acc row b (128 lanes) = sum over k of in0[k] * W[b*128 + lane, k], k = 256 (2 chunks of 128).
   Weight row g = b*256 + k is loaded into R_CYCLIC slot 0 one word ahead of its MULT.
   Pass 2: out row b = in1 row b * acc row b (lanes past 560 are padding).
   LD and MULT read LR operands after the same word's INC, so pointers are set one step ahead. #}
    SET LR2 CR0 ; SET LR5 CR0 ; SET LR4 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.weight }} LR0 ;;
{% for b in range(5) %}
{% for kr in range(2) %}
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR3 CR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if kr == 0 %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR2 {{ cr.weight }} LR0 ; INC LR2 1 ; INC LR4 1 ;;
b{{ b }}k{{ kr }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.weight }} LR0 ; INC LR2 1 ; BLT.S LR3 {{ cr.last }} b{{ b }}k{{ kr }} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_acc }}.L {{ cr.acc }} LR5 ;;
    INC LR5 1 ; SET LR4 CR0 ;;
{% endfor %}
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
{% for b in range(5) %}
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.acc }} LR0 ; INC LR6 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full if b < 4 else cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endfor %}
    HALT ;;
