{% macro select_row(window, mask, acc, suffix='') %}
    MULT.RC.VE {{ window }} LR4 {{ mask }} LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; {{ acc }} {{ suffix }} ;;
{% endmacro %}
{% macro select_group(first, advance='') %}
    {{ select_row('LR5', 0, first, '; LD.MULT.CYCLIC LR3 ' ~ cr.in1 ~ ' LR5 ; INC LR3 1 ; INC LR4 1') }}
    {{ select_row('LR6', 1, 'ACC.ADD', '; LD.MULT.CYCLIC LR3 ' ~ cr.in1 ~ ' LR5 ; INC LR3 1') }}
    {{ select_row('LR7', 2, 'ACC.ADD', '; LD.MULT.CYCLIC LR3 ' ~ cr.in1 ~ ' LR5 ; INC LR3 1') }}
    {{ select_row('LR9', 3, 'ACC.ADD', advance) }}
{% endmacro %}

    # Build one equality gate per token, as in the lane-major selector.
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 {{ cr.tokens }} ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.keys }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_keys }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.pred }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.pred }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR0 {{ cr.keys }} ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_keys }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.pred }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.pred }} ; INC LR8 1 ; INC LR9 32 ; INC LR7 64 ;;
    LD.MASK LR8 {{ cr.keys }} ; INC LR6 96 ; INC LR5 64 ; SET LR10 CR0 ;;
    INC LR5 64 ; DEC LR13 1 ;;
chunk:
    # Place four packed 32-lane rows in disjoint quarters of the output.
    # The mask drops padding even when an all-zero row decodes to 2^-127.
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR5 ; SET LR3 LR10 ; SET LR4 LR13 ; SET LR12 LR10 ;;
    {{ select_group('ACC.ADD.FIRST', '; ADD LR3 LR12 ' ~ cr.step ~ ' ; LD.MULT.CYCLIC LR3 ' ~ cr.in1 ~ ' LR5 ; ADD LR12 LR12 ' ~ cr.step) }}
token:
    {{ select_group('ACC.ADD', '; ADD LR3 LR12 ' ~ cr.step ~ ' ; LD.MULT.CYCLIC LR3 ' ~ cr.in1 ~ ' LR5 ; ADD LR12 LR12 ' ~ cr.step ~ ' ; BLT.S LR4 ' ~ cr.before_last ~ ' token') }}
    {{ select_group('ACC.ADD') }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR10 4 ;;
    BLT.S LR2 {{ cr.chunks }} chunk ;;
    HALT ;;
