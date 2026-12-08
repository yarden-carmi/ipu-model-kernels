{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set panels = (kh * kw + (31 if cin <= 4 else 1)) // (32 if cin <= 4 else 2) %}
{% set height = cr.input_hw ~ '.H' %}
{% set width = cr.input_hw ~ '.L' %}
{% set last_x = cr.output_hw ~ '.L' %}
{% set last_y = cr.output_hw ~ '.H' %}
{% set parts = 3 %}
{% set patch_tail = cr.tail ~ '.H' %}

{# Gather a column's receptive fields directly from pixel rows. Each
   scratch row holds two 64-channel taps or 32 four-channel taps. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 {{ padding }} ; SET LR5 {{ cr.origin }} ; SET LR11 CR0 ;;
    INC LR11 2 ;;
column:
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR4 {{ padding }} ; SET LR10 LR5 ; DEC LR6 1 ;;
gather_y:
    SET LR7 LR4 ; SET LR8 LR3 ; SET LR9 LR10 ;;
{% if cin > 4 %}
{% for ky in range(kh) %}
{% for kx in range(kw) %}
{% set t = ky * kw + kx %}
    BLT.S LR7 CR0 zero_{{t}} ;;
    BGE.S LR7 {{ height }} zero_{{t}} ;;
    BLT.S LR8 CR0 zero_{{t}} ;;
    BGE.S LR8 {{ width }} zero_{{t}} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; B sample_{{t}} ;;
zero_{{t}}:
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
sample_{{t}}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 off on {{ 'LR11' if t % 2 else 'LR0' }}
    {%- if t % 2 or t == kh * kw - 1 %} ; ACTIVATE.QUANTIZE identity {{ full if t % 2 else patch_tail }} {{ qi }} {{ cr.patches }} LR6 ; INC LR6 1{% endif %}
    {%- if kx + 1 < kw %} ; INC LR8 1 ; INC LR9 1{% endif %} ;;
{% endfor %}
{% if not loop.last %}
    INC LR7 1 ; SET LR8 LR3 ; ADD LR9 LR9 {{ cr.steps }}.H ;;
{% endif %}
{% endfor %}
{% else %}
    SET LR15 LR13 ; SET LR12 LR3 ;;
    SET LR14 CR0 ; SET LR11 CR0 ; INC LR12 {{ kw }} ;;
{% for ky in range(kh) %}
    SET LR8 LR3 ; SET LR9 LR10 ;;
gather_kx_{{ky}}:
    BLT.S LR7 CR0 zero_small_{{ky}} ;;
    BGE.S LR7 {{ height }} zero_small_{{ky}} ;;
    BLT.S LR8 CR0 zero_small_{{ky}} ;;
    BGE.S LR8 {{ width }} zero_small_{{ky}} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; B sample_small_{{ky}} ;;
zero_small_{{ky}}:
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
sample_small_{{ky}}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD14 4 ; INC LR11 1 ; INC LR8 1 ; INC LR9 1 ; BNE LR11 {{ cr.limits }}.H next_small_{{ky}} ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR6 ; INC LR6 1 ; SET LR11 CR0 ; SET LR15 LR13 ; B advance_small_{{ky}} ;;
next_small_{{ky}}:
    ADDBI LRD14 4 ;;
advance_small_{{ky}}:
    BLT.S LR8 LR12 gather_kx_{{ky}} ;;
    {% if not loop.last %}INC LR7 1 ; ADD LR10 LR10 {{ width }} ;;{% endif %}
{% endfor %}
{% if (kh * kw) % 32 %}
    ACTIVATE.QUANTIZE identity {{ patch_tail }} {{ qi }} {{ cr.patches }} LR6 ; INC LR6 1 ;;
{% endif %}
{% endif %}
    INC LR2 1 ; INC LR4 {{ stride }} ; ADD LR10 LR10 {{ cr.steps }}.L ; BLT.S LR2 {{ last_y }} gather_y ;;

    SET LR7 CR0 ; SET LR8 LR1 ; SET LR9 CR0 ;;
channel:
{% for b in range(3) %}
    LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; {{ 'ACC.ADD.FIRST' if b == 0 else 'ACC.ADD' }} ;;
{% endfor %}
    SET LR12 CR0 ; SET LR14 CR0 ;;
    INC LR14 {{ panels-1 }} ;;
panel:
{% for part in range(parts) %}
    SET LR2 CR0 ; SET LR6 LR12 ; LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ;;
    DEC LR2 1 ; LD.MULT.CYCLIC LR6 {{ cr.patches }} LR0 ;;
    {% if out0_d2 > 1 %}
dot_{{part}}:
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR2 {{ full }} ; INC LR2 1 ; INC LR6 {{ panels }} ; LD.MULT.CYCLIC LR6 {{ cr.patches }} LR0 ; BLT.S LR2 {{ cr.limits }}.L dot_{{part}} ;;
    {% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR2 {{ full }} ; INC LR2 1 {% if loop.last %}; INC LR12 1 ; BLT.S LR12 LR14 panel{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    ADD LR8 LR8 {{ cr.channels }}.H ; INC LR9 1 ; BLT.S LR9 {{ cr.channels }}.L channel ;;
    INC LR1 1 ; INC LR3 {{ stride }} ; INC LR5 {{ stride }} ; BLT.S LR1 {{ last_x }} column ;;
    HALT ;;
