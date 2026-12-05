{% set packed_n = ((n + 63) // 64) * 64 %}
{% set nt = (2 * packed_n + 127) // 128 %}
{% macro mac(lane) %}MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% endmacro %}
    SET LR5 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    SET LR0 CR0 ;;
batch:
    SET LR10 CR0 ;;
row:
    SET LR4 CR0 ; SET LR11 CR0 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% for r in range(2) %}
    SET LR6 LR5 ;;
{% if r %}    INC LR6 {{ in0_d1 }} ;;{% endif %}
{% for j in range(in0_d1) %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR3 CR0 ;;
{% if in0_d3 > 1 %}
    SET LR12 CR0 ; SET LR13 CR0 ; DEC LR3 1 ;;
    INC LR12 {{ in0_d3 - 1 }} ; INC LR13 {{ in0_d3 - 1 }} ;;
    DEC LR12 2 ;;
lane_{{ r }}_{{ j }}:
    {{ mac('LR3') }} ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; BLT.S LR3 LR12 lane_{{ r }}_{{ j }} ;;
{% endif %}
    {{ mac('LR13' if in0_d3 > 1 else 'LR3') }}{% if not (loop.last and r == 1) %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %}{% if not loop.last %} ; INC LR6 1{% endif %} ;;
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; INC LR11 1 ; INC LR4 1 ;;
    SET LR12 CR0 ;;
    INC LR12 {{ nt }} ;;
    BLT.S LR11 LR12 tile ;;
    INC LR5 {{ 2 * in0_d1 }} ; INC LR10 2 ; SET LR12 CR0 ;;
    INC LR12 {{ in0_d2 }} ;;
    BLT.S LR10 LR12 row ;;
    INC LR9 1 ; SET LR12 CR0 ;;
    INC LR12 {{ in0_d0 }} ;;
    BLT.S LR9 LR12 batch ;;
    HALT ;;
