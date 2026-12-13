{% for i in range(5) %}
    {% if i %}INC LR11 1 ;{% endif %} LD.LUT {{ i }} CR0 LR11 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ;;
    SET LR10 {{ cr.rows }} ;;
{% if s0_k % in0_d3 == 0 and in0_d3 <= 128 and in0_d3 > 1 %}
    SET LR11 CR0 ;; INC LR11 {{ in0_d3 }} ;;
{% endif %}
row:
    SET LR4 {{ cr.minusone }} ; SET LR6 {{ cr.tiles }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 LR8 ; SET LR7 {{ cr.k }} ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 {{ cr.minusone }} ;;
lane:
{% if s0_k % in0_d3 == 0 and in0_d3 <= 128 and in0_d3 > 1 %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.lastlane }} lane ;;
    INC LR2 1 ; SUB LR7 LR7 LR11 ;;
    BNE LR7 CR0 chunk ;;
{% else %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ; DEC LR7 1 ;;
    BEQ LR7 CR0 finish ;;
    BLT.S LR3 {{ cr.lastlane }} lane ;;
    INC LR2 1 ; B chunk ;;
{% endif %}
finish:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ; INC LR5 1 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    SET LR9 LR5 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR9 8 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR9 ;;
    DEC LR6 1 ; BNE LR6 CR1 tile ;;
    DEC LR10 1 ; BNE LR10 CR1 row ;;
    SET LR5 CR0 ; SET LR10 {{ cr.rows }} ;;
norm_row:
    SET LR9 LR5 ;;
    INC LR9 8 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
{% for i in range((s2_channels + 127) // 128) %}
    MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ cr.full }}.L{% if not loop.last %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC {{ lr.scale }} CR0 LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 {{ lr.epsilon }} CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
    SET LR3 CR0 ; SET LR7 CR0 ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
    INC LR3 128 ; INC LR7 1 ;;
{% for i in range((s2_channels + 127) // 128) %}
    SET LR9 LR5 ;;
    INC LR9 {{ 8 + i }} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR7 ;;
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ; SET LR6 CR0 ;;
{% if i %}    INC LR6 {{ i }} ;;{% endif %}
    ADD LR6 LR6 {{ lr.weight }} ; LD.MULT R0 LR6 CR0 ;;
    SET LR9 LR5 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST{% if i %} ; INC LR9 {{ i }}{% endif %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
{% endfor %}
    INC LR5 {{ (s2_channels + 127) // 128 }} ; DEC LR10 1 ; BNE LR10 CR1 norm_row ;;
    HALT ;;
