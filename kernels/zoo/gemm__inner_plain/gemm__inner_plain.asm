{% set q = cr.scratch_q ~ '.L' %}
{% set f = cr.full ~ '.L' %}
{% set t = cr.full ~ '.H' %}
{% set tiles = (s0_n + 127) // 128 %}
{% macro mac() %}MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; ACC.ADD{% endmacro %}
{% for i in range(5) %}
{% if i %}INC LR15 1 ; {% endif %}LD.LUT {{ i }} CR0 LR15 ;;
{% endfor %}
SET LR15 {{ cr.rows }} ; SET LR8 CR0 ; SET LR5 CR0 ;;
SET LR0 CR0 ;;
SET LR12 CR0 ; SET LR13 CR0 ; DEC LR15 1 ;;
INC LR13 {{ tiles + 1 }} ; INC LR12 125 ;;
row:
SET LR4 CR0 ; SET LR6 CR0 ; SET LR11 LR5 ;;
DEC LR4 1 ;; DEC LR11 1 ;;
tile:
LD.MULT R0 LR5 {{ cr.in1 }} ; SET LR2 LR8 ; SET LR7 CR0 ;;
MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR7 1 ;;
{# On the peeled MAC, replace R0 only after consuming its final lane. #}
{% for chunk in range((s0_k + 127) // 128) %}
{% set count = [128, s0_k - chunk * 128] | min %}
SET LR3 LR7 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% if 2 < count < 128 %} ; SET LR9 CR0{% endif %} ;;
{% if 3 < count < 128 %}
INC LR9 {{ count - 3 }} ;;
{% endif %}
{% if count > 1 %}
lane_{{ chunk }}:
{{ mac() }} ; INC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% if count > 2 %} ; BLT.S LR3 {{ 'LR12' if count == 128 else 'LR9' }} lane_{{ chunk }}{% endif %} ;;
{% endif %}
{{ mac() }} ; INC LR3 1{% if not loop.last %} ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }}{% else %} ; ACTIVATE.QUANTIZE identity {{ f }} {{ q }} {{ cr.tmp }} LR6 ; INC LR5 1{% endif %} ;;
{% endfor %}
INC LR6 1 ;; BLT.S LR6 LR14 tile ;;
MULT.VE LR0 CR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;

{% for i in range(tiles) %}
{% set ds = t if loop.last else f %}
SET LR6 CR0 ;; {% if i %}INC LR6 {{ i }} ;;{% endif %} LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
MULT.RC.VS LR0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }} ;;
{% endfor %}
ACTIVATE.QUANTIZE identity {{ f }} {{ q }} {{ cr.tmp }} LR14 ;;
LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR0 ; SET LR6 CR0 ;;
LD.MULT R0 LR6 {{ cr.norm }} ;; 
MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; INC LR6 1 ;; LD.MULT R0 LR6 {{ cr.norm }} ;;
MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ cr.scalar }}.L {{ q }} {{ cr.tmp }} LR14 ;;
{% for i in range(tiles) %}
{% set ds = t if loop.last else f %}
SET LR6 CR0 ; LD.MULT R0 LR14 {{ cr.tmp }} ;; {% if i %}INC LR6 {{ i }} ;;{% endif %} LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; INC LR6 2 ; ACTIVATE.QUANTIZE identity {{ f }} {{ q }} {{ cr.tmp }} LR13 ;;
LD.MULT R0 LR6 {{ cr.norm }} ;; LD.MULT.CYCLIC LR13 {{ cr.tmp }} LR0 ;;
MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ;;
{% endfor %}
ADD LR8 LR8 {{ cr.input_chunks }} ; DEC LR15 1 ; BNE LR15 CR0 row ;;
HALT ;;
