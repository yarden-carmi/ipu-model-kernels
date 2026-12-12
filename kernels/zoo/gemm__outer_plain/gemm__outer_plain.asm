{% macro mac(i, name, fin=false) %}
{%- if fin and i == 127 %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
{%- else %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; INC LR3 1{% if fin %} ; BEQ LR3 {{ cr.kend }} {{ name }}_last{% else %}{% if i == 1 %} ; INC LR7 1{% elif i == 125 %} ; DEC LR5 1{% elif i == 127 %} ; BNE LR5 CR0 {{ name }}_chunk{% endif %}{% endif %} ;;
{%- endif %}
{% endmacro %}
{% macro pass(name, weights, first) %}
    LD.MULT R0 LR7 {{ weights }} ; ADD LR4 LR2 LR13 ; SET LR5 {{ cr.Cm1 }} ;;
    MULT.RC.VE LR11 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR7 1 ; BEQ LR5 CR0 {{ name }}_final ;;
{{ name }}_chunk:
    LD.MULT R0 LR7 {{ weights }} ; SET LR3 LR12 ;;
{% for i in range(32) %}
    {{ mac(i * 4, name) }}{{ mac(i * 4 + 1, name) }}{{ mac(i * 4 + 2, name) }}{{ mac(i * 4 + 3, name) }}
{% endfor %}
{{ name }}_final:
    LD.MULT R0 LR7 {{ weights }} ; SET LR3 LR12 ; BLT.S {{ cr.kend }} LR12 {{ name }}_last ;;
{{ name }}_final_loop:
    {{ mac(0, name, true) }}
    B {{ name }}_final_loop ;;
{{ name }}_last:
{% set last_count = [((k - 1) % 128) + 1, 3] | min %}
{% for i in range(last_count) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if i < last_count - 1 %} ; INC LR3 1{% endif %} ;;
{% endfor %}
{{ name }}_done:
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR1 {{ cr.d0m1 }} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    DEC LR10 1 ; INC LR11 128 ; DEC LR12 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.w }} LR11 ; SET LR8 {{ cr.Cm1 }} ;;
    INC LR8 2 ;;
d0_start:
    SET LR9 {{ cr.nm1 }} ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR6 1 ; INC LR7 1 ; SET LR13 CR0 ;;
out_start:
    SET LR15 LR7 ;;
    {{ pass('hi', cr.w, true) }}
    SET LR7 LR15 ;;
    {{ pass('lo', cr.wlo, false) }}
    BNE LR13 {{ cr.tlast }} out_full ;;
out_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; SET LR13 CR0 ;;
    ADD LR7 LR6 LR8 ; ADD LR6 LR6 LR8 ; DEC LR9 1 ; BNE LR9 CR0 out_start ;;
    ADD LR2 LR2 LR14 ; DEC LR1 1 ; BNE LR1 CR0 d0_start ;;
    HALT ;;
out_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; INC LR13 1 ; SET LR7 LR6 ; B out_start ;;
