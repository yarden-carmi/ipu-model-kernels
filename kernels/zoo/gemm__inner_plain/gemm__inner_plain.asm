{% set k = (s0_k + 127) // 128 %}
{% set full = cr.ds ~ '.L' %}
{% set one = cr.ds ~ '.H' %}
{% set q = cr.q ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set slots = ['LR0','LR1','LR2','LR3'] %}
{% set cached = k if k <= 4 else 3 %}
{% for j in range(5) %}
    {% if j %}INC LR15 1 ; {% endif %}LD.LUT {{ j }} CR0 LR15 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR4 CR0 ;;
    ADD LR2 LR2 LR2 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    ADD LR3 LR1 LR2 ; SET LR10 CR0 ; SET LR11 CR0 ;;
{% for j in range(cached) %}
    {% if j %}INC LR4 1 ; {% endif %}LD.MULT.CYCLIC LR4 {{ cr.in0 }} {{ slots[j] }} ;;
{% endfor %}
    SET LR4 CR0 ; SET LR12 {{ lr.last }} ;;
    DEC LR8 1 ; LD.MULT R1 LR10 {{ cr.in1 }} ;;
    LD.MULT R0 LR4 {{ cr.w }} ;;
channel:
{% for j in range(k) %}
{% set d = cr.tail ~ '.L' if loop.last else full %}
{% if j >= cached %}
    SET LR9 CR0 ;;
    INC LR9 {{ j }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR3 ;;
{% endif %}
    MULT.RC.VV {{ slots[[j, 3] | min] }} R0 0 LR0 {{ d }} {{ iq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ d }}{% if not loop.last %} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }}{% endif %} ;;
{% endfor %}
    ADD LR7 LR11 LR1 ;;
    MULT.EE LR7 CR1 0 LR0 {{ one }} {{ cr.qf_in1 }}.L ; AGG.SUM LR0 {{ one }} ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR8 ; BGE.S LR5 LR12 sum_begin ;;
    INC LR5 1 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ; BNE LR11 {{ cr.lane_last }} next_lane ;;
    SET LR11 CR0 ; INC LR10 1 ; LD.MULT R1 LR10 {{ cr.in1 }} ; B channel ;;
next_lane:
    INC LR11 1 ; B channel ;;
sum_begin:
    SET LR6 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
{% if s0_n > 1 %}
    MULT.RC.VS LR0 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR0 {{ one }} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
{% if s0_n > 2 %}
    SUB LR7 LR12 CR1 ;;
sum_more:
    MULT.RC.VS LR0 0 LR0 {{ one }} {{ q }} ; AGG.SUM LR0 {{ one }} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; BLT.S LR6 LR7 sum_more ;;
{% endif %}
{% endif %}
    MULT.RC.VS LR0 0 LR0 {{ one }} {{ q }} ; AGG.SUM{% if s0_n == 1 %}.FIRST{% endif %} LR0 {{ one }} ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR8 ; LD.MULT.CYCLIC LR0 {{ cr.norm }} LR0 ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ; SET LR7 CR1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ one }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.norm }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ one }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ one }} {{ q }} {{ cr.tmp }} LR8 ;;
    LD.MULT R1 LR8 {{ cr.tmp }} ; SET LR6 CR0 ;;
    INC LR8 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
output:
    MULT.RC.VE LR0 LR1 0 LR0 {{ one }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR8 ; LD.MULT.CYCLIC LR6 {{ cr.gamma }} LR0 ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ one }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ one }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; BGE.S LR6 LR12 finish ;;
    INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; B output ;;
finish:
    HALT ;;
