{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set q = cr.scratch_qf ~ '.H' %}
{% set k = (s0_n + 127) // 128 %}
{% macro weightload() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
{% macro mac() %}MULT.RC.VE LR0 LR3 0 LR0 {{f}} {{qi}} ; ACC.ADD{% endmacro %}
{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %}{% if loop.last %} SET LR10 CR0 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    INC LR10 {{ s0_m }} ; DEC LR8 1 ;;
row:
    SET LR4 CR0 ; SET LR6 CR0 ;; INC LR6 {{ k }} ; DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR9 CR0 ; {{ weightload() }} ;; INC LR9 {{ (s0_k + 127) // 128 }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{f}} {{qi}} ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; DEC LR9 1 ;;
    SET LR3 CR0 ; SET LR7 CR0 ; {{ weightload() }} ;;
    DEC LR3 1 ; INC LR7 125 ;;
    BNE LR9 CR0 lane ;;
    {% if s0_k % 128 == 1 %}B last_lane ;;
    {% elif s0_k % 128 != 0 %}SET LR7 CR0 ;;
    {% if s0_k % 128 == 2 %}DEC LR7 1 ;;
    {% elif s0_k % 128 > 3 %}INC LR7 {{s0_k % 128 - 3}} ;;
    {% endif %}{% endif %}
lane:
    {{ mac() }} ; {{ weightload() }} ; INC LR3 1 ; BLT.S LR3 LR7 lane ;;
last_lane:
    {{ mac() }} ; INC LR3 1 ; BNE LR9 CR0 chunk ;;
    LD.MULT R0 LR5 {{cr.in1}} ; DEC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{f}} {{cr.qf_in1}}.L ; ACC.ADD ; SET LR7 CR0 ;;
    INC LR7 {{7 + k}} ;; SUB LR7 LR7 LR6 ;;
    ACTIVATE.QUANTIZE identity {{f}} {{cr.scratch_qf}}.L {{cr.tmp}} LR7 ;;
    INC LR5 1 ; BNE LR6 CR0 tile ;;
    SET LR0 CR0 ; SET LR3 CR0 ;; INC LR3 128 ;;
    {% for i in range(k) %}
    SET LR7 CR0 ;; INC LR7 {{ 8 + i }} ; LD.MULT.CYCLIC LR7 {{cr.tmp}} LR3 ;;
    MULT.RC.VS LR3 0 LR0 {{cr.tail ~ '.L' if loop.last else f}} {{cr.scratch_qf}}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{cr.tail ~ '.L' if loop.last else f}} ;;
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{f}} {{q}} {{cr.tmp}} LR0 ; LD.MULT.CYCLIC LR13 CR0 LR0 ;;
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{f}} {{q}} ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR14 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.ADD ; SET LR7 CR0 ; ACTIVATE.QUANTIZE rsqrt {{f}} {{q}} {{cr.tmp}} LR0 ;;
    INC LR7 3 ; ACTIVATE.QUANTIZE identity {{f}} {{q}} {{cr.tmp}} LR7 ;;
    LD.MULT R0 LR7 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.SUB ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{f}} {{q}} {{cr.tmp}} LR7 ;;
    LD.MULT.CYCLIC LR0 {{cr.tmp}} LR0 ; ADD LR9 LR3 LR3 ;;
    MULT.RC.VS LR0 0 LR0 {{f}} {{q}} ; ACC.ADD.FIRST ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{f}} {{q}} {{cr.tmp}} LR7 ;;
    LD.MULT.CYCLIC LR7 {{cr.tmp}} LR3 ;;
    DEC LR7 2 ; LD.MULT R0 LR15 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.ADD ;;
    LD.MULT R0 LR7 {{cr.tmp}} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{f}} {{q}} ; ACC.SUB ; INC LR7 1 ; LD.MULT R0 LR7 {{cr.tmp}} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{f}} {{q}} ; ACC.SUB ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{f}} {{q}} {{cr.tmp}} LR7 ;;
    LD.MULT.CYCLIC LR7 {{cr.tmp}} LR3 ;;
    LD.MULT R0 LR15 CR0 ;;
    MULT.RC.VV LR3 R0 0 LR0 {{f}} {{q}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{f}} {{q}} {{cr.tmp}} LR7 ;;
    LD.MULT R0 LR7 {{cr.tmp}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{f}} {{q}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{f}} {{q}} {{cr.tmp}} LR7 ;;
    LD.MULT.CYCLIC LR7 {{cr.tmp}} LR9 ; SET LR2 LR5 ;;
    {% for i in range(k) %}
    SET LR7 CR0{% if loop.first %} ; DEC LR2 {{k}}{% endif %} ;; INC LR7 {{ 8 + i }} ; LD.MULT R0 LR7 {{cr.tmp}} ;;
    MULT.VE LR0 {{cr.input_scale}} 0 LR0 {{f}} {{cr.scratch_qf}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{f}} {{q}} {{cr.tmp}} LR0 ;;
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.SUB ; SET LR7 CR0 ;; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{f}} {{q}} {{cr.tmp}} LR7 ;;
    LD.MULT R0 LR7 {{cr.tmp}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{f}} {{q}} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR9 R0 0 LR0 {{f}} {{q}} ; ACC.ADD ; LD.MULT R0 LR0 {{cr.tmp}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{f}} {{q}} ; ACC.ADD ;;
    MULT.RC.VV LR9 R0 0 LR0 {{f}} {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{f}} {{cr.qf_weight}}.L {{cr.tmp}} LR0 ;;
    LD.MULT.CYCLIC LR0 {{cr.tmp}} LR3 ; SET LR7 CR0 ;; {% if i %}INC LR7 {{i}} ;;{% endif %}
    LD.MULT R0 LR7 {{cr.weight}} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{f}} {{cr.qf_weight}}.L ; ACC.ADD.FIRST ; INC LR7 {{k}} ; LD.MULT R0 LR7 {{cr.weight}} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{f}} {{cr.qf_weight}}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail ~ '.L' if loop.last else f}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1{% if loop.last %} ; DEC LR10 1{% endif %} ;;
    {% endfor %}
    INC LR8 {{(s0_k + 127) // 128}} ; BNE LR10 CR0 row ;;
    HALT ;;
