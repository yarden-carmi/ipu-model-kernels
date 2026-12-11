{% set chunks = (k + 127) // 128 %}
{% set rows = (2 * out0_d1 + 127) // 128 %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro guard_base() %}
    SET LR13 CR0 ;;
{% if (((n + 1) // 2 * rows) // 255) > 32 %}
    SET LR14 CR0 ;;
{% for i in range(((((n + 1) // 2 * rows) // 255) + 254) // 255) %}
    INC LR14 {{ [255, (((n + 1) // 2 * rows) // 255) - i * 255] | min }} ;;
{% endfor %}
guard_count_{{ caller() }}:
    INC LR13 255 ; DEC LR14 1 ; BLT.S CR0 LR14 guard_count_{{ caller() }} ;;
{% else %}
{% for i in range(((n + 1) // 2 * rows) // 255) %}    INC LR13 255 ;;{% endfor %}
{% endif %}
{% if ((n + 1) // 2 * rows) % 255 %}    INC LR13 {{ ((n + 1) // 2 * rows) % 255 }} ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR9 {{ cr.batches }} ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR11 CR0 ;;
{% if act_out0 != 'sigmoid' %}
{% call guard_base() %}init{% endcall %}
    INC LR13 3 ;;
    LD.MULT R0 LR13 {{ cr.b }} ;;
    SET LR12 CR0 ;; INC LR12 64 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.guard }} LR12 ;;
{% endif %}
batch:
    SET LR8 {{ cr.counts }}.H ; SET LR6 CR0 ; SET LR10 CR0 ;;
pair:
    SET LR3 LR11 ; SET LR2 CR0 ; SET LR5 {{ cr.counts }}.L ;;
row:
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; SET LR1 CR0 ;;
lane:
    SET LR12 LR3 ; SET LR13 LR6 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% for i in range(chunks) %}
    LD.MULT.CYCLIC LR13 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR1 {{ ds }} {% if not loop.last %}; INC LR12 1 ; INC LR13 1 ; LD.MULT R0 LR12 {{ cr.in0 }}{% else %}; INC LR2 1 ; INC LR3 {{ chunks }}{% endif %} ;;
{% endfor %}
    INC LR1 1 ;;
    BLT.S LR2 {{ cr.pixels }} no_wrap ;;
    SET LR2 CR0 ; SET LR3 LR11 ; INC LR6 {{ chunks }} ;;
no_wrap:
{% if (2 * out0_d1) % 128 %}
    SET LR14 CR0 ;; INC LR14 {{ (2 * out0_d1) % 128 }} ;;
    SET LR15 CR0 ;; INC LR15 1 ;;
    BEQ LR5 LR15 last_lanes ;;
{% endif %}
    SET LR14 CR0 ;; INC LR14 128 ;;
{% if (2 * out0_d1) % 128 %}last_lanes:{% endif %}
    BLT.S LR1 LR14 lane ;;
    LD.MULT R0 LR10 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% if act_out0 == 'sigmoid' %}
    SET LR12 CR0 ;;
{% for i in range(5) %}    LD.LUT {{ i }} {{ cr.lut }} LR12 ;; INC LR12 1 ;;{% endfor %}
    SET LR14 CR0 ; SET LR12 CR0 ;; INC LR14 1 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    INC LR12 2 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR12 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% call guard_base() %}sig{% endcall %}
    LD.MULT R0 LR13 {{ cr.b }} ; SET LR15 LR13 ;;
    INC LR15 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; LD.MULT R0 LR15 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ oq }} {{ cr.guard }} LR0 ; INC LR15 1 ;;
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; LD.MULT R0 LR15 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.guard }} LR0 ;;
    SET LR15 LR13 ; LD.MULT R0 LR14 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB.FIRST ; LD.MULT R0 LR12 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; LD.MULT R0 LR15 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR12 ;;
    SET LR15 LR13 ; SET LR1 CR0 ;; INC LR15 9 ; INC LR1 128 ; LD.MULT.CYCLIC LR15 {{ cr.b }} LR0 ;;
    INC LR15 1 ; LD.MULT.CYCLIC LR15 {{ cr.b }} LR1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB.FIRST ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; LD.MULT R0 LR12 {{ cr.guard }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    SET LR12 CR0 ;;
{% for i in range(5) %}    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR12 ;; INC LR12 1 ;;{% endfor %}
    ACTIVATE.QUANTIZE exp2 {{ ds }} {{ oq }} {{ cr.guard }} LR14 ;;
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    LD.MULT.CYCLIC LR14 {{ cr.guard }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ;;
{% else %}
    SET LR12 CR0 ;; INC LR12 65 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR12 ;;
{% call guard_base() %}clamp{% endcall %}
    LD.MULT R0 LR13 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
    INC LR13 1 ;; LD.MULT R0 LR13 {{ cr.b }} ;;
    SET LR12 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR13 1 ; LD.MULT R0 LR13 {{ cr.b }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.guard }} LR12 ;;
{% for i in range(31) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR12 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.guard }} LR12 ;;
{% endfor %}
    SET LR12 CR0 ;; INC LR12 64 ;; LD.MULT R0 LR12 {{ cr.guard }} ;;
    SET LR12 CR0 ;; LD.MULT.CYCLIC LR12 {{ cr.guard }} LR0 ;;
{% for i in range(32) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if not loop.last %}; INC LR12 1{% endif %} ;;
{% if not loop.last %}    LD.MULT.CYCLIC LR12 {{ cr.guard }} LR0 ;;{% endif %}
{% endfor %}
    SET LR12 CR0 ;;
{% call guard_base() %}correction{% endcall %}
    INC LR12 66 ; INC LR13 6 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.guard }} LR12 ;;
    DEC LR12 1 ;; LD.MULT R0 LR12 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD.FIRST ; LD.MULT R0 LR13 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR12 ;;
    LD.MULT R0 LR12 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ; LD.MULT R0 LR13 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR12 ;;
    LD.MULT R0 LR12 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR12 ;;
    LD.MULT.CYCLIC LR12 {{ cr.guard }} LR0 ;; INC LR12 1 ;; LD.MULT R0 LR12 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; INC LR13 2 ; LD.MULT R0 LR13 {{ cr.b }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD ;;
{% endif %}
{% if (2 * out0_d1) % 128 %}
    SET LR15 CR0 ;; INC LR15 1 ;;
    BEQ LR5 LR15 tail_store ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.out0 }} LR7 ;;
{% if (2 * out0_d1) % 128 %}
    B stored ;;
tail_store:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ oq }} {{ cr.out0 }} LR7 ;;
stored:
{% endif %}
    INC LR7 1 ; INC LR10 1 ; DEC LR5 1 ;;
    BLT.S CR0 LR5 row ;;
    DEC LR8 1 ;;
    BLT.S CR0 LR8 pair ;;
{% for i in range((out0_d1 * chunks) // 255) %}    INC LR11 255 ;;{% endfor %}
{% if (out0_d1 * chunks) % 255 %}    INC LR11 {{ (out0_d1 * chunks) % 255 }} ;;{% endif %}
    DEC LR9 1 ;;
    BLT.S CR0 LR9 batch ;;
    HALT ;;
