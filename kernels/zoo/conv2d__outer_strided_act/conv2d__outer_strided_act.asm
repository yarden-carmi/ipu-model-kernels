{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set pitch = (in0_d2 + 127) // 128 %}
{% set blocks = (out0_d1 + 127) // 128 %}
{% macro block(b) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR7 LR3 ; SET LR8 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR5 1 ;;
xtap_{{b}}:
    {% if padding %}BLT.S LR7 CR0 omitx_{{b}} ;;
    BGE.S LR7 {{ cr.width }} omitx_{{b}} ;;{% endif %}
    SET LR9 LR7 ; {% if pitch == 2 %}ADD LR9 LR9 LR9 ;{% endif %} SET LR12 CR0 ;;
ci_{{b}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR2 ; SET LR13 LR2 ;;
    {% if pitch == 2 %}ADD LR14 LR9 CR1 ; LD.MULT R1 LR14 {{ cr.in0 }} ;;{% endif %}
    ADD LR9 LR9 {{ cr.plane }} ;;
    {% for y in range(kh) %}
    {% if padding %}BLT.S LR13 CR0 omity_{{b}}_{{y}} ;;
    BGE.S LR13 {{ cr.height }} omity_{{b}}_{{y}} ;;{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ q }} ; ACC.ADD {% if padding %}; B nexty_{{b}}_{{y}}{% endif %} ;;
    {% if padding %}
omity_{{b}}_{{y}}:
    INC LR5 1 ;;
nexty_{{b}}_{{y}}:
    {% endif %}
    INC LR5 1 ; INC LR11 1 ; INC LR13 1 ;;
    {% endfor %}
    INC LR12 1 ; BLT.S LR12 {{ cr.channels }} ci_{{b}} ;;
    {% if padding %}B nextx_{{b}} ;;
omitx_{{b}}:
    ADD LR5 LR5 {{ cr.skipx }} ;;
nextx_{{b}}:
    {% endif %}
    INC LR7 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.xtaps }} xtap_{{b}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == blocks - 1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 {% if padding %}; DEC LR2 {{ padding }}{% endif %} ;;
output_y:
    SET LR3 CR0 {% if padding %}; DEC LR3 {{ padding }}{% endif %} ;;
output_x:
    SET LR5 CR0 ;;
    {% for b in range(blocks) %}{{ block(b) }}{% endfor %}
    INC LR3 {{ stride }} ; BLT.S LR3 {{ cr.ends }}.L output_x ;;
    INC LR2 {{ stride }} ; BLT.S LR2 {{ cr.ends }}.H output_y ;;
    HALT ;;
