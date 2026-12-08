{% set features = out0_d1 * out0_d3 %}
{% set stride = (4 * out0_d3 + 127) // 128 %}
{% set pad_row = stride == 2 and features <= 128 %}
{% set emit_step = 1 if pad_row else stride %}

# Transpose eight sequence positions at a time, scaling on the input load
# stream. Each scratch row holds sixteen consecutive packed features.
{% macro transpose_group(count, more) %}
{% for f in range(count) %}
    MULT.VE LR0 {{ cr.coefficient }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ;
    ADD LR5 LR5 {{ cr.blocks }} ; {% if f %} ADDBI LRD10 1 ; {% else %} SET LR10 {{ cr.scatter_lo }} ; SET LR11 {{ cr.scatter_hi }} ; {% endif %}
    {% if f + 1 < count or more %} LD.MULT R0 LR5 {{ cr.in0 }} ; {% endif %}
    {% if f + 1 == count %} INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.tile }} LR6 ; {% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro gather(count, ds, unrolled=false) %}
{% set halves = (count + 7) // 8 %}
{% for h in range(halves) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ;
    {% if h == 0 and unrolled %} DEC LR14 1 ; {% endif %}
    {% if h + 2 == halves and unrolled %} SET LR7 CR0 ; {% endif %}
    {% if h %} ADDBI LRD10 8 ; {% endif %}
    {% if h % 2 == 1 %} ADDBI LRD8 8 ; {% elif h % 2 == 0 and h %} ADDBI LRD8 -8 ; {% endif %}
    {% if h % 2 == 1 and h + 1 < halves %} INC LR7 1 ; LD.MULT R0 LR7 {{ cr.tile }} ; {% endif %}
    {% if h + 1 == halves %}
    INC LR1 {{ emit_step }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;
    {% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro pass(part) %}
{% set count = [128, features - 128 * part] | min %}
    SET LR1 LR15 ; SET LR4 LR2 ; SET LR3 CR0 ;;
    DEC LR1 {{ emit_step - part }} ; SET LR14 {{ cr.sequence_and_step }}.L ; {% if part %} ADD LR4 LR4 {{ cr.sequence_and_step }}.H ; {% endif %} ;;
tile_{{ part }}:
    SET LR5 LR4 ; SET LR6 CR0 ; SET LR8 {{ cr.indices_lo }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    SET LR9 {{ cr.indices_hi }} ; DEC LR6 1 ;;
    ADDB LRD8 LR3 ;;
{% for g in range((count + 15) // 16) %}
{{ transpose_group([16, count - g * 16] | min, (g + 1) * 16 < count) }}
{% endfor %}
    SET LR8 {{ cr.indices_lo }} ; SET LR9 {{ cr.indices_hi }} ; SET LR12 CR0 ;;
    INC LR12 7 ; SET LR6 CR0 ;;
emit_{{ part }}:
{% if out0_d2 % 8 == 0 %}{% for e in range(8) %}
    {% if e == 0 %} SET LR7 CR0 ; SET LR10 {{ cr.indices_lo }} ; SET LR11 {{ cr.indices_hi }} ; LD.MULT R0 LR7 {{ cr.tile }} ;; {% endif %}
{{ gather(count, cr.active ~ ('.L' if count == 128 else '.H'), true) }}
{% if pad_row %}
    MULT.VE LR0 CR0 0 LR0 {{ cr.active }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endif %}
    ADDBI LRD8 {{ 8 if (count + 7) // 8 % 2 == 0 else 16 }} ; {% if e < 7 %} SET LR10 {{ cr.indices_lo }} ; SET LR11 {{ cr.indices_hi }} ; LD.MULT R0 LR7 {{ cr.tile }} ; {% endif %} ;;
{% endfor %}
{% else %}
    SET LR7 CR0 ; SET LR10 {{ cr.indices_lo }} ; SET LR11 {{ cr.indices_hi }} ; LD.MULT R0 LR7 {{ cr.tile }} ;;
{{ gather(count, cr.active ~ ('.L' if count == 128 else '.H')) }}
{% if pad_row %}
    MULT.VE LR0 CR0 0 LR0 {{ cr.active }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endif %}
    DEC LR14 1 ; DEC LR12 1 ; ADDBI LRD8 {{ 8 if (count + 7) // 8 % 2 == 0 else 16 }} ; {% if out0_d2 % 8 == 0 %} BLT.S CR0 LR12 emit_{{ part }} ; {% endif %} ;;
{% if out0_d2 % 8 %}
    BZ LR14 pass_end_{{ part }} ;;
    BGE.S LR12 CR0 emit_{{ part }} ;;
{% endif %}
{% endif %}
    INC LR6 8 ; BZ LR14 pass_end_{{ part }} ;;
    INC.MODP2 LR3 LR6 7 ;;
    BNE LR3 CR0 tile_{{ part }} ;;
    INC LR4 1 ; BEQ CR0 CR0 tile_{{ part }} ;;
pass_end_{{ part }}:
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
batch:
{% for part in range((features + 127) // 128) %}
{{ pass(part) }}
{% endfor %}
    SET LR15 LR1 ; ADD LR2 LR2 {{ cr.batch_stride }} ;;
    BLT.S LR2 LR13 next_batch ;;
    HALT ;;
next_batch:
    INC LR15 1 ; BEQ CR0 CR0 batch ;;
