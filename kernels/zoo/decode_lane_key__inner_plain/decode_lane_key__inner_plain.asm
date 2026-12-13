{% macro select_row(acc, suffix='') %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; {{ acc }} {{ suffix }} ;;
{% endmacro %}

    # Build one equality gate per token, as in the lane-major selector.
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 {{ cr.tokens }} ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.keys }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_keys }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.pred }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.pred }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR0 {{ cr.keys }} ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_keys }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.pred }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.pred }} ;;
chunk:
    # Each token contributes one full width chunk at the same lane positions.
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; ADD LR3 LR2 {{ cr.step }} ; SET LR4 CR0 ;;
    {{ select_row('ACC.ADD.FIRST', '; LD.MULT.CYCLIC LR3 ' ~ cr.in1 ~ ' LR0 ; ADD LR3 LR3 ' ~ cr.step ~ ' ; INC LR4 1') }}
token:
    {{ select_row('ACC.ADD', '; LD.MULT.CYCLIC LR3 ' ~ cr.in1 ~ ' LR0 ; ADD LR3 LR3 ' ~ cr.step ~ ' ; INC LR4 1 ; BLT.S LR4 ' ~ cr.last_token ~ ' token') }}
    {{ select_row('ACC.ADD') }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.chunks }} chunk ;;
    HALT ;;
