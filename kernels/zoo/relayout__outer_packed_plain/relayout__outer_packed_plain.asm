{# Each input row contains interleaved heads. A cyclic window picks the
   head and the group of eight channels; reshape compacts that group. #}
{% set chunks = (in0_d1 + 7) // 8 %}
{% set per_row = 16 // in0_d0 %}
{% set pipeline = chunks >= 2 and chunks != per_row + 1 and in0_d2 >= 2 %}
{% set step = rows_per_x - (chunks - 1) // per_row %}
{# Update the head offset only after the last cyclic-window reset. #}
{% set fused = pipeline and chunks >= 4 and (chunks <= per_row or chunks >= per_row + 4) %}
{% macro spatial(h, ahead=false, next_head=false) %}
{% for c in range(chunks) %}
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD10 0 ;
{% if c % per_row == 0 %}
    SET LR1 LR8 ;
{% else %}
    INC LR1 {{ 8 * in0_d0 }} ;
{% endif %}
    ADDBI LRD10 {{ 8 if c else -8 * (chunks - 1) }}
{% if next_head and c == 0 %}
    ; ADD LR7 LR7 {{ cr.loop_limit }}
{% elif next_head and c == chunks - 3 %}
    ; INC LR8 1
{% endif %}
{% if loop.last %}
    ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{% if ahead %}
    ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S LR2 LR7 head_{{ h }}
{% elif next_head %}
    ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0
{% endif %}
{% elif (c + 1) % per_row == 0 %}
    ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0
{% elif ahead and c == chunks - 2 %}
    ; INC LR4 {{ step }}
{% elif next_head and c == chunks - 2 %}
    ; SET LR4 CR0
{% endif %}
    ;;
{% endfor %}
{% endmacro %}
{% macro head(h) %}
{% if not fused %}
    SET LR4 CR0 ; SET LR8 CR0 ; ADD LR7 LR2 {{ cr.pipeline_limit if pipeline else cr.loop_limit }} ;;
    INC LR8 {{ h }} ; SET LR10 {{ cr.dst_lo }} ; SET LR11 {{ cr.dst_hi }} ;;
{% if chunks > 1 %}
    ADDBI LRD10 {{ 8 * (chunks - 1) }}{% if pipeline %} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0{% endif %} ;;
{% endif %}
{% endif %}
head_{{ h }}:
{% if pipeline %}
    {{ spatial(h, true) }}
    {{ spatial(h, next_head=fused and h + 1 < in0_d0) }}
{% else %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    {{ spatial(h) }}
    INC LR4 {{ step }} ; BLT.S LR2 LR7 head_{{ h }} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR12 {{ cr.src_lo }} ; SET LR13 {{ cr.src_hi }} ;;
{% if fused %}
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    DEC LR2 1 ; SET LR10 {{ cr.dst_lo }} ; SET LR11 {{ cr.dst_hi }} ;;
    ADD LR7 LR2 {{ cr.pipeline_limit }} ; ADDBI LRD10 {{ 8 * (chunks - 1) }} ;;
{% else %}
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
{% endif %}
{% for h in range(in0_d0) %}
    {{ head(h) }}
{% endfor %}
    HALT ;;
