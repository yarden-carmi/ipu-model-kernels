{# Walk packed spatial groups. Split each destination word at source-row and
   source-chunk boundaries; each fragment is a contiguous scalar gather. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR6 {{ (out0_d2 + 8) // 9 - 1 }} ; INC LR7 {{ 9 * ((in0_d2 + 127) // 128) }} ;;
batch:
{% set width = out0_d3 %}
{% set chunks = (in0_d2 + 127) // 128 %}
{% for head in range(out0_d1) %}
    SET LR13 CR0 ; SET LR14 LR5 ;;
group_{{ head }}:
{% for word in range((9 * width + 127) // 128) %}
    SET LR10 CR0 ;;
    DEC LR10 1 ;;
{% for segment in range(9) %}
{% set start = [word * 128, segment * width] | max %}
{% set end = [(word + 1) * 128, (segment + 1) * width] | min %}
{% if start < end %}
{% if segment >= out0_d2 - ((out0_d2 + 8) // 9 - 1) * 9 %}
    BEQ LR13 LR6 skip_{{ head }}_{{ word }}_{{ segment }} ;;
{% endif %}
{% for chunk in range((head * width) // 128, ((head + 1) * width + 127) // 128) %}
{% set a = [start, segment * width + chunk * 128 - head * width] | max %}
{% set b = [end, segment * width + (chunk + 1) * 128 - head * width] | min %}
{% if a < b %}
    SET LR8 LR14 ; SET LR9 CR0 ; SET LR11 CR0 ;;
    INC LR8 {{ segment * chunks + chunk }} ; INC LR11 {{ b - a - 1 }} ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ; {% if a - segment * width + head * width - chunk * 128 == 0 %}DEC LR9 1{% else %}INC LR9 {{ a - segment * width + head * width - chunk * 128 - 1 }}{% endif %} ; SET LR12 CR0 ;;
gather_{{ head }}_{{ word }}_{{ segment }}_{{ chunk }}:
{% if head == 2 and word == 0 and segment == 0 and b - a <= 32 %}
{% for i in range(b - a) %}
    MULT.EE LR9 {{ cr.coefficient_small if out0_d3 <= 40 else cr.coefficient }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.one }}.L ; INC LR9 1 ; INC LR10 1 ;;
{% endfor %}
{% else %}
    MULT.EE LR9 {{ cr.coefficient_small if out0_d3 <= 40 else cr.coefficient }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.one }}.L ; INC LR9 1 ; INC LR10 1 ; INC LR12 1 ; BLT.S LR12 LR11 gather_{{ head }}_{{ word }}_{{ segment }}_{{ chunk }} ;;
{% endif %}
{% endif %}
{% endfor %}
{% if segment >= out0_d2 - ((out0_d2 + 8) // 9 - 1) * 9 %}
skip_{{ head }}_{{ word }}_{{ segment }}:
{% endif %}
{% endif %}
{% endfor %}
    BEQ LR13 LR6 store_tail_{{ head }}_{{ word }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr['ds' ~ word] }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B stored_{{ head }}_{{ word }} ;;
store_tail_{{ head }}_{{ word }}:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr['ds' ~ word] }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
stored_{{ head }}_{{ word }}:
    INC LR1 1 ;;
{% endfor %}
    ADD LR14 LR14 LR7 ; INC LR13 1 ; BLT.S LR13 LR6 group_{{ head }} ;;
{% endfor %}
    ADD LR5 LR5 {{ cr.plane }} ; INC LR4 1 ; BLT.S LR4 {{ cr.batches }} batch ;;
    HALT ;;
