{% set iq = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set pack = [64, 128 // out0_d0] | max %}
{% set run = pack * out0_d0 %}
{% set rows = (run + 127) // 128 %}
{% set groups = (out0_d1 + pack - 1) // pack %}
{% set last = ((out0_d1 - 1) % pack + 1) * out0_d0 %}
{% set chunks = (k + 127) // 128 %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR7 CR0 ;;
    SET LR5 CR0 ; SET LR15 {{ cr.channel_ds }} ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
{% if act_out0 != 'sigmoid' and n >= 96 and m > 1 %}
    SET LR4 LR13 ;;
    INC LR4 3 ;;
    LD.MULT R0 LR4 {{ cr.b }} ;;
    SET LR1 CR0 ;;
    INC LR1 16 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% endif %}
channel:
    SET LR14 CR0 ; SET LR6 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ;;
    ADD LR9 LR9 {{ cr.group_info }}.L ;;
group:
{% if last != run %}
    DEC LR9 1 ;;
    BNE LR9 CR0 full_group ;;
    SET LR12 CR0 ;;
{% set lastrows = (last + 127) // 128 %}
{% for i in range(lastrows // 255) %}    INC LR12 255 ;;{% endfor %}
{% if lastrows % 255 %}    INC LR12 {{ lastrows % 255 }} ;;{% endif %}
    B spatial ;;
full_group:
{% endif %}
    SET LR12 CR0 ;;
{% for i in range(rows // 255) %}    INC LR12 255 ;;{% endfor %}
{% if rows % 255 %}    INC LR12 {{ rows % 255 }} ;;{% endif %}
spatial:
    SET LR11 CR0 ; SET LR8 CR0 ; DEC LR12 1 ;;
    DEC LR11 1 ; INC LR8 127 ;;
{% if last % 128 and last != run %}
    BNE LR9 CR0 group_width ;;
    BNE LR12 CR0 width_done ;;
    DEC LR8 {{ 128 - last % 128 }} ; B width_done ;;
group_width:
{% if not run % 128 %}    B width_done ;;{% endif %}
{% endif %}
{% if run % 128 %}
    BNE LR12 CR0 width_done ;;
    DEC LR8 {{ 128 - run % 128 }} ;;
{% endif %}
{% if last % 128 or run % 128 %}
width_done:
{% endif %}
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
{% if out0_d0 > 1 %}
    SET LR3 CR0 ;;
    ADD LR3 LR3 {{ cr.group_info }}.H ;;
{% endif %}
{% if chunks <= 4 %}
    SET LR1 CR0 ; SET LR4 LR5 ;;
{% for c in range(chunks) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR1{% if c %} ; INC LR4 1 ; INC LR1 128{% endif %} ;;
{% endfor %}
{% endif %}
lane:
{% if chunks <= 4 %}
    ADD LR4 LR14 LR6 ; SET LR1 CR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% for c in range(chunks) %}
    MULT.RC.VV LR1 R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{{ '.FIRST' if not c else '' }} LR11 {{ ds }}{% if not c %} ; INC LR11 1{% else %} ; INC LR1 128{% endif %}{% if not loop.last %} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
{% else %}
    ADD LR4 LR14 LR6 ; SET LR1 LR5 ;;
{% for c in range(chunks) %}
    LD.MULT R0 LR4 {{ cr.in0 }}{% if c %} ; INC LR4 1{% endif %} ;;
    LD.MULT.CYCLIC LR1 {{ cr.w }} LR0{% if c %} ; INC LR1 1{% endif %} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{{ '.FIRST' if not c else '' }} LR11 {{ ds }}{% if not c %} ; INC LR11 1{% endif %} ;;
{% endfor %}
{% endif %}
{% if out0_d0 > 1 %}
    ADD LR6 LR6 {{ cr.pitch }} ; INC LR2 1 ;;
    BLT.S LR2 LR3 next_lane ;;
    SET LR6 CR0 ; SET LR2 CR0 ;;
{% endif %}
    INC LR14 {{ chunks }} ;;
next_lane:
    BLT.S LR11 LR8 lane ;;
    LD.MULT R0 LR7 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% if act_out0 == 'sigmoid' %}
    SET LR1 CR0 ;;
{% for i in range(5) %}    LD.LUT {{ i }} {{ cr.lut }} LR1 ;; INC LR1 1 ;;{% endfor %}
    SET LR3 CR0 ; SET LR1 CR0 ;;
    INC LR3 1 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR3 ;;
    LD.MULT R0 LR3 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    INC LR1 2 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    LD.MULT R0 LR13 {{ cr.b }} ; SET LR4 LR13 ;;
    INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.guard }} LR0 ;;
    SET LR4 LR13 ; LD.MULT R0 LR3 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB.FIRST ; LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR3 ;;
    LD.MULT R0 LR3 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR1 ;;
    SET LR4 LR13 ; SET LR8 CR0 ;;
    INC LR4 9 ; INC LR8 128 ; LD.MULT.CYCLIC LR4 {{ cr.b }} LR0 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.b }} LR8 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB.FIRST ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    SET LR1 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR1 ;; INC LR1 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE exp2 {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.guard }} LR3 ;;
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.guard }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
{% elif m == 1 %}
{% set phases = 8 if act_out0 == 'silu' else 1 %}
    LD.MULT R0 LR13 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.full }}.H {{ cr.guard }} LR0 ;;
{% for phase in range(phases) %}
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD.FIRST ; SET LR4 LR13 ;;
    INC LR4 11 ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.b }} ;;
{% if phases > 1 %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 {{ phase + 1 }} ; LD.MULT R0 LR4 {{ cr.b }} ;;
{% endif %}
    SET LR1 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 {{ phase + 2 }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
{% endfor %}
    SET LR4 LR13 ;;
    INC LR4 8 ;;
    LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; SET LR1 CR0 ;;
    INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.full }}.H {{ cr.guard }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
{% for phase in range(phases) %}
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.full }}.H ; AGG.SUM{{ '.FIRST' if loop.first else '' }} LR0 {{ ds }} ;;
{% endfor %}
{% else %}
{% if n >= 96 %}
    SET LR1 CR0 ;;
    INC LR1 17 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
{% endif %}
    LD.MULT R0 LR13 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
{% if n >= 96 %}
    SET LR4 LR13 ;;
    INC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.b }} ;;
    SET LR1 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.b }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% for i in range(7) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% endfor %}
    SET LR1 CR0 ;;
    INC LR1 16 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;
{% for i in range(8) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 {% endif %} ;;
    {% if not loop.last %}LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;{% endif %}
{% endfor %}
    SET LR1 CR0 ; SET LR4 LR13 ;;
    INC LR1 18 ; INC LR4 6 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
    DEC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;
    INC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR4 2 ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD ;;
{% endif %}
{% endif %}
{% macro store(d) %}
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 == 'sigmoid' or n >= 96 or m == 1 else 'generic' }} {{ d }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
{% endmacro %}
{% if last % 128 or run % 128 %}
    BNE LR12 CR0 store_full ;;
{% if last % 128 and last != run %}
    BNE LR9 CR0 store_group_end ;;
    {{ store(cr.tail ~ '.L') }}
    B stored ;;
store_group_end:
{% endif %}
{% if run % 128 %}
    {{ store(cr.tail ~ '.H') }}
    B stored ;;
{% else %}
    B store_full ;;
{% endif %}
store_full:
{% endif %}
    {{ store(cr.full ~ '.L') }}
stored:
    INC LR10 1 ;;
    BNE LR12 CR0 spatial ;;
{% if last == run %}
    DEC LR9 1 ;;
{% endif %}
    BNE LR9 CR0 group ;;
    INC LR7 1 ; DEC LR15 1 ; INC LR5 {{ chunks }} ;;
    BLT.S CR0 LR15 channel ;;
    HALT ;;
