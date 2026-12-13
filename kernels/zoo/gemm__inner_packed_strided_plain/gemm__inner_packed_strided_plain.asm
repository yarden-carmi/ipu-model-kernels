{% for i in range(5) %}
    {% if i %}INC LR11 1 ;{% endif %} LD.LUT {{ i }} CR0 LR11 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ;; INC LR11 126 ;;
    SET LR10 {{ cr.rows }} ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;; DEC LR4 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 LR8 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR7 CR0 ;; INC LR7 {{ s0_k // 128 }} ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;; DEC LR3 1 ;;
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 LR11 lane ;;
    INC LR2 1 ; DEC LR7 1 ;;
    BNE LR7 CR0 chunk ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    SET LR9 LR5 ;; INC LR9 8 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR9 ;;
    INC LR5 1 ; DEC LR6 1 ; DEC LR4 1 ;;
    BNE LR6 CR0 tile ;;
    SET LR8 LR2 ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    SET LR5 CR0 ; SET LR10 {{ cr.rows }} ;;
norm_row:
{% set q = cr.full ~ '.H' %}
{% set k = (s2_channels + 127) // 128 %}
{% for i in range(k) %}
    SET LR9 LR5 ;; INC LR9 {{ 8 + i }} ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.downscale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR9 ;;
{% endfor %}
    SET LR9 LR5 ;;
    INC LR9 8 ; SET LR3 CR0 ;; INC LR3 128 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
{% for i in range(k) %}
    MULT.RC.VS LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ cr.full }}.L{% if not loop.last %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC {{ lr.scale }} CR0 LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ q }} ; ACC.ADD.FIRST ; SET LR6 CR0 ;;
    INC LR6 6 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ q }} {{ cr.tmp }} LR6 ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.final_scale }} 0 LR0 {{ cr.full }}.L {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ q }} {{ cr.tmp }} LR6 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 {{ lr.epsilon }} CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ cr.full }}.L {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR3 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; ADD LR9 LR3 LR3 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ q }} ; ACC.ADD.FIRST ; SET LR8 CR0 ;;
    INC LR8 5 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ q }} {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR9 ; SET LR7 CR0 ; SET LR4 CR0 ;; INC LR4 1 ;;
{% for i in range(k) %}
    SET LR8 LR5 ;; INC LR8 {{ 8 + i }} ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.input_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ q }} {{ cr.tmp }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ q }} ; ACC.SUB ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ q }} {{ cr.tmp }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
{% for j in range(4) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ cr.full }}.L {{ q }} ; ACC.ADD{% if j == 1 %} ; DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ q }} {{ cr.tmp }} LR4 ; SET LR8 LR7 ;;
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ; ADD LR6 LR7 {{ lr.weight }} ;;
    LD.MULT R0 LR6 CR0 ; INC LR8 {{ k }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ q }} ; ACC.ADD.FIRST ; ADD LR6 LR8 {{ lr.weight }} ; LD.MULT R0 LR6 CR0 ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ q }} ; ACC.ADD ; SET LR8 LR5 ; INC LR7 1 ;;
{% if i %}    INC LR8 {{ i }} ;;{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
{% endfor %}
    INC LR5 {{ (s2_channels + 127) // 128 }} ; DEC LR10 1 ; BNE LR10 CR1 norm_row ;;
    HALT ;;
