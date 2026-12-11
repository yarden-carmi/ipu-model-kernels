{% set chunks = (s0_k + 127) // 128 %}
{% set f = cr.full ~ '.L' %}
{% macro dot(first) -%}
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; AGG.SUM{% if first %}.FIRST{% endif %} LR10 {{ f }} ; INC LR10 1
{%- endmacro %}
{# Hold one weight chunk while accumulating it into all live row slots. #}
{% macro sweep(i) %}
    LD.MULT.CYCLIC LR14 {{ cr.w }} LR0 ; SET LR15 LR9 ; SET LR10 CR0 ;;
    LD.MULT R0 LR15 {{ cr.in0 }} ; DEC LR10 1 ; INC LR14 1 ; BLT.S LR7 CR0 last_{{ i }} ;;
dot_{{ i }}:
    {{ dot(i == 0) }} ; ADD LR15 LR15 {{ cr.chunks }} ; LD.MULT R0 LR15 {{ cr.in0 }} ; BLT.S LR10 LR6 dot_{{ i }} ;;
last_{{ i }}:
    {{ dot(i == 0) }} ; {% if i == chunks - 1 %}SET LR9 LR15{% else %}INC LR9 1{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR13 CR0 ;;
    DEC LR2 1 ; INC LR1 {{ (s0_n + 127) // 128 }} ; INC LR13 64 ;;
{% for i in range((s0_n + 127) // 128) %}
    INC LR8 {{ [128, s0_n - 128 * i] | min }} ;;
{% endfor %}
channel:
    SET LR9 CR0 ; SET LR11 LR4 ; SET LR12 {{ cr.rows }} ;;
group:
    SET LR7 LR12 ; SET LR14 LR3 ; BLT.S LR12 LR13 short_group ;;
    SET LR7 LR13 ;;
short_group:
    SET LR6 LR7 ; SUB LR12 LR12 LR7 ;;
    DEC LR6 3 ; DEC LR7 2 ;;
{% for i in range(chunks) %}
    {{ sweep(i) }}
{% endfor %}
    INC LR9 1 ; SET LR10 CR0 ; LD.MULT R0 LR4 {{ cr.b }} ;;
epilogue:
    MULT.EE LR5 CR1 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; AGG.SUM LR10 {{ cr.one }}.L ; LD.MULT R0 LR11 {{ cr.in1 }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ f }} {{ cr.qf_in1 }}.L ; AGG.SUM LR10 {{ cr.one }}.L ; LD.MULT R0 LR11 {{ cr.c }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ f }} {{ cr.qf_c }}.L ; AGG.SUM LR10 {{ cr.one }}.L ; ADD LR11 LR11 LR1 ; BLT.S LR7 LR10 store ;;
    INC LR10 1 ; LD.MULT R0 LR4 {{ cr.b }} ; B epilogue ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; BNE LR12 CR0 group ;;
    ADD LR3 LR3 {{ cr.chunks }} ; INC LR5 1 ; DEC LR8 1 ; BEQ LR8 CR1 end ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    BLT.S LR5 LR6 channel ;;
    SET LR5 CR0 ; INC LR4 1 ; B channel ;;
end:
    HALT ;;
