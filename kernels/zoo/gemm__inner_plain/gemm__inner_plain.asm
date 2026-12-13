{% macro mac(extra='') %}
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.weight }} LR0 ; INC LR4 1 ; INC LR9 1{{ extra }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR12 CR0 ; SET LR10 CR1 ;;
    DEC LR12 1 ;;
row:
    SET LR3 CR0 ; SET LR4 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.weight }} LR0 ;;
tile:
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR7 LR1 ; SET LR8 {{ cr.chunks }} ;;
{% if s0_k >= 128 %}
{% if s0_k % 128 %}    DEC LR8 1 ;; {% endif %}
chunk:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR9 LR12 ;;
    INC LR7 1 ;;
lane:
    {{ mac(' ; BLT.S LR9 ' ~ cr.last ~ ' lane') }}
    {{ mac(' ; DEC LR8 1 ; BNE LR8 CR1 chunk') }}
{% endif %}
{% if s0_k % 128 %}
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR9 LR12 ;;
{% for group in range((s0_k % 128 + 31) // 32) %}
{% for lane in range([32, s0_k % 128 - group * 32] | min) %}
    {{ mac() }}
{% endfor %}
{% endfor %}
{% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR10 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    INC LR3 1 ; BEQ LR3 {{ cr.last_tile }} last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; B stored ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
stored:
    INC LR2 1 ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.weight }} LR0 ;;
    BLT.S LR3 {{ cr.tiles }} tile ;;
    ADD LR1 LR1 {{ cr.chunks }} ; DEC LR15 1 ; BNE LR15 CR1 row ;;
    HALT ;;
