{% set ds = cr.full ~ '.L' %}
{% set qi = cr.qf_in1 ~ '.L' %}
{% set qx = cr.qf_in0 ~ '.L' %}
{% set qp = cr.qf_in2 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{# Produce a 0/6 mismatch by clamping max(gain*(v-s), gain*(s-v)). #}
{% macro mismatch(q, scratch, load, nextoffset, nextlane) %}
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R1 {{ load }} ;;
    MULT.EE {{ nextlane }} {{ cr.gain }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ qp }} {{ cr.work }} LR0 ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB.FIRST ;;
    MULT.EE {{ nextlane }} {{ cr.gain }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; LD.MULT R1 LR0 {{ cr.work }} ;;
    MULT.VE LR4 CR1 0 LR0 {{ ds }} {{ qp }} ; ACC.MAX ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ qp }} {{ cr.work }} {{ scratch }} ; LD.MULT R0 {{ nextoffset }} ;;
{% endmacro %}
    SET LR1 CR1 ; SET LR2 CR1 ; SET LR3 CR1 ;;
    INC LR2 1 ; INC LR3 2 ; INC LR4 128 ;;
    ADD LR10 LR12 CR1 ;;
    ADD LR11 LR10 CR1 ;;
dst:
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ qp }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qp }} {{ cr.work }} LR3 ; SET LR6 CR0 ;;
lane:
    {# Candidate lanes follow source order; LR7 selects this destination's index row. #}
    SET LR5 CR0 ; ADD LR9 LR6 LR4 ;;
src:
    LD.MULT R0 LR5 {{ cr.indices }} ;;
    {{ mismatch(qi, 'LR1', 'LR7 ' ~ cr.in1, 'LR5 ' ~ cr.in0, 'LR4') }}
    {{ mismatch(qx, 'LR2', 'LR8 ' ~ cr.values, 'LR1 ' ~ cr.work, 'LR9') }}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qp }} ; ACC.SUB.FIRST ; LD.MULT R0 LR2 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qp }} ; ACC.SUB ; LD.MULT R0 LR11 {{ cr.values }} ;;
    MULT.EE LR0 {{ cr.six }} 0 LR0 {{ ds }} {{ qp }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu {{ ds }} {{ qp }} {{ cr.work }} LR0 ; LD.MULT R0 LR3 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qp }} ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.work }} ; INC LR5 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qp }} ; AGG.MAX LR6 {{ ds }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qp }} {{ cr.work }} LR3 ; BLT.S LR5 LR13 src ;;
    INC LR6 1 ; INC LR7 1 ;;
    BLT.S LR6 LR4 lane ;;

    {# Convert the 0/6 predicate to complementary exact 0/1 payload gates. #}
    LD.MULT R0 LR3 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qp }} ; ACC.ADD.FIRST ; LD.MULT R0 LR10 {{ cr.values }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qp }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ ds }} {{ qp }} {{ cr.work }} LR1 ; LD.MULT R0 LR11 {{ cr.values }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qp }} ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qp }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qp }} {{ cr.work }} LR2 ; LD.MULT R0 LR8 {{ cr.in2 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.work }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qp }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR12 {{ cr.values }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qp }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR8 ;;
    INC LR8 1 ;;
    BLT.S LR8 LR12 dst ;;
    HALT ;;
