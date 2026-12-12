{% set nchunks = (s0_k + 127) // 128 %}
{% set ntiles = (s0_n + 127) // 128 %}
{% for i in range(5) %}
    LD.LUT {{ i }} CR0 LR13 ;;
{% if not loop.last %}    INC LR13 1 ;;{% endif %}
{% endfor %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 {{ cr.rows }} ;;
    DEC LR5 1 ; SET LR10 CR0 ;;
row:
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
{% for tile in range(ntiles) %}
    SET LR6 LR10 ; MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    DEC LR6 1 ;;
{% for j in range(nchunks) %}
{% set count = [128, s0_k - 128 * j] | min %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR3 CR0 ; INC LR6 1 ;;
    DEC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% if count > 1 %}
lane_{{ tile }}_{{ j }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BLT.S LR3 {{ lr.limit_full if count == 128 else lr.limit_tail }} lane_{{ tile }}_{{ j }} ;;
{% endif %}
    SET LR7 CR0 ;;
    INC LR7 {{ count - 1 }} ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    SET LR7 CR0 ;;
{% if tile %}    INC LR7 {{ tile }} ;;{% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR7 ;;
{% endfor %}
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
{% for t in range(ntiles) %}
    SET LR7 CR0 ;;
{% if t %}    INC LR7 {{ t }} ;;{% endif %}
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ cr.full }}.L ;;
{% endfor %}
    SET LR7 {{ cr.tiles }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR12 CR0 LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR9 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE rsqrt {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
{% if ntiles > 1 %}    DEC LR5 {{ ntiles - 1 }} ;;{% endif %}
{% for t in range(ntiles) %}
    SET LR7 CR0 ;;
{% if t %}    INC LR7 {{ t }} ;;{% endif %}
{% if t %}
    SET LR6 {{ cr.tiles }} ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
{% endif %}
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    SET LR6 {{ cr.tiles }} ;;
    INC LR6 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    ADD LR6 LR14 LR7 ;;
    LD.MULT R0 LR6 CR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% if not loop.last %}    INC LR5 1 ;;{% endif %}
{% endfor %}
    ADD LR10 LR10 {{ cr.chunks }} ; DEC LR8 1 ; BNE LR8 CR1 row ;;
    HALT ;;
