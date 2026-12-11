{% set ow = out0_d3 %}
{% set oh = out0_d2 %}
{% set pitch = (in0_d3 + 127) // 128 %}
{% set fast = stride == 1 and kh <= 3 and kw <= 3 and ow % 16 == 0 and ow <= 256 and cin // groups <= 4 and oh % 2 == 0 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro step(r, d) %}
{% if d %}{{ 'INC' if d > 0 else 'DEC' }} {{ r }} {{ d | abs }}{% endif %}
{% endmacro %}

{# Dot-product fallback: one coefficient row per horizontal phase. #}
{% macro scalar_slot(s) %}
    SET LR14 CR0 ;;
pixel_{{s}}:
    LD.MULT R0 LR1 {{ cr.weights }} ; ADD LR9 LR1 CR1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR10 {{ cr.full }}.H ; LD.MULT R0 LR9 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ cr.full }}.H ;;
    SET LR6 LR2 ; SET LR8 LR15 ; SET LR13 LR14 ;;
    {% if (s * stride - padding) %}
    {{ step('LR6', s * stride - padding) }} ; {{ step('LR8', (s * stride - padding) * pitch) }} ;;
    {% endif %}
chunk_{{s}}:
    BLT.S LR13 {{ cr.ends }}.L phase_init_{{s}} ;;
    DEC LR13 128 ; INC LR8 1 ; B chunk_{{s}} ;;
phase_init_{{s}}:
    SET LR11 CR0 ; SET LR5 LR1 ; SET LR9 CR0 ;;
    INC LR11 125 ; INC LR9 16 ; INC LR5 2 ;;
phase_{{s}}:
    BLT.S LR13 LR9 phase_digit_{{s}} ;;
    DEC LR13 16 ; INC LR11 16 ; B phase_{{s}} ;;
phase_digit_{{s}}:
    BEQ LR13 CR0 phase_ready_{{s}} ;;
    DEC LR13 1 ; INC LR5 2 ; B phase_digit_{{s}} ;;
phase_ready_{{s}}:
    SET LR7 CR0 ; SET LR13 CR0 ;;
    {% for i in range(pitch - 1) %}INC LR13 128 ;;{% endfor %}
ci_{{s}}:
    {% for ky in range(kh) %}
    BLT.S LR6 CR0 omit_{{s}}_{{ky}} ;;
    BGE.S LR6 {{ cr.bounds }}.L omit_{{s}}_{{ky}} ;;
    BLT.S LR14 {{ cr.ends }}.L left_zero_{{s}}_{{ky}} ;;
    SUB LR9 LR8 CR1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; B left_ok_{{s}}_{{ky}} ;;
left_zero_{{s}}_{{ky}}:
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
left_ok_{{s}}_{{ky}}:
    SET LR9 CR0 ;;
    INC LR9 255 ;;
    INC LR9 1 ;;
    BGE.S LR14 LR13 right_zero_{{s}}_{{ky}} ;;
    INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR9 ; B right_ok_{{s}}_{{ky}} ;;
right_zero_{{s}}_{{ky}}:
    INC LR8 1 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR9 ;;
right_ok_{{s}}_{{ky}}:
    SET LR9 CR0 ; INC LR13 128 ;;
    INC LR9 128 ;;
    DEC LR8 1 ; BGE.S LR14 LR13 mid_zero_{{s}}_{{ky}} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR9 ; B mid_ok_{{s}}_{{ky}} ;;
mid_zero_{{s}}_{{ky}}:
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR9 ;;
mid_ok_{{s}}_{{ky}}:
    LD.MULT R0 LR5 {{ cr.weights }} ; DEC LR13 128 ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.weights }} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ full }} ; DEC LR5 1 ;;
omit_{{s}}_{{ky}}:
    INC LR5 32 ; INC LR6 1 ; INC LR8 {{ pitch }} ;;
    {% endfor %}
    {% if cin // groups > 1 %}
    DEC LR8 {{ kh * pitch }} ; ADD LR8 LR8 {{ cr.stepc }} ; DEC LR6 {{ kh }} ;;
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.channels }}.H ci_{{s}} ;;
    {% endif %}
    INC LR10 1 ; INC LR14 {{ stride }} ;;
    BLT.S LR10 {{ cr.ends }}.L partial_{{s}} ;;
    {{ store(full) }}
    SET LR10 CR0 ;;
partial_{{s}}:
    BLT.S LR14 {{ cr.ends }}.H pixel_{{s}} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endmacro %}
{% macro segment(chunk, slot, lo, hi) %}
{% set tag = chunk ~ '_' ~ slot %}
{% set delta = chunk * 128 - slot * ow - padding %}
{% set base = delta // 128 %}
{% set start = delta % 128 %}
    SET LR6 LR2 ; SET LR8 LR15 ; SET LR7 CR0 ;;
    SET LR13 CR0 ;;
    {% if start %}INC LR13 {{ start }} ;;{% endif %}
    {% if slot %}INC LR6 1 ; INC LR8 {{ pitch }} ;;{% endif %}
    {% if padding %}DEC LR6 {{ padding }} ; DEC LR8 {{ padding * pitch }} ;;{% endif %}
seg_{{tag}}:
{% for ky in range(kh) %}
    {% if padding %}
    SET LR9 LR6 ;;
    {% if ky %}INC LR9 {{ ky }} ;;{% endif %}
    BLT.S LR9 CR0 skip_{{tag}}_{{ky}} ;;
    BGE.S LR9 {{ cr.bounds }}.L skip_{{tag}}_{{ky}} ;;
    {% endif %}
    {% for n in range((start + kw - 1) // 128 + 1 + (1 if (start + kw - 1) % 128 else 0)) %}
    {% set col = base + n %}
    {% set dst = ['LR0', 'LR11', 'LR14'][n] %}
    {% if n == 2 %}ADD LR14 LR11 LR11 ;;{% endif %}
    {% if 0 <= col < pitch %}
    {% if ky * pitch + col == 0 %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} {{ dst }} ;;
    {% elif ky * pitch + col == 1 %}
    ADD LR9 LR8 CR1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} {{ dst }} ;;
    {% else %}
    SET LR9 LR8 ;;
    INC LR9 {{ ky * pitch + col }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} {{ dst }} ;;
    {% endif %}
    {% else %}
    LD.MULT.CYCLIC LR0 {{ cr.weights }} {{ dst }} ;;
    {% endif %}
    {% endfor %}
    SET LR10 LR13 ; LD.MULT R0 LR5 {{ cr.weights }} ;;
    {% for kx in range(kw) %}
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 {% if not loop.first %}; INC LR10 1{% endif %} ; LD.MULT R0 LR5 {{ cr.weights }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 {% if not loop.last %}; LD.MULT R0 LR5 {{ cr.weights }}{% endif %} ;;
    {% endfor %}
    {% if padding %}
    B next_{{tag}}_{{ky}} ;;
skip_{{tag}}_{{ky}}:
    INC LR5 {{ 2 * kw }} ;;
next_{{tag}}_{{ky}}:
    {% endif %}
{% endfor %}
    {% if cin // groups > 1 %}
    ADD LR8 LR8 {{ cr.stepc }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.channels }}.H seg_{{tag}} ;;
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR1 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR11 CR0 ; DEC LR3 1 ;;
    INC LR11 128 ;;
channel:
    SET LR2 CR0 ; SET LR15 LR4 ;;
pair:
{% if fast %}
    SET LR5 LR1 ;;
    {% for b in range((2 * ow + 127) // 128) %}
    LD.MULT R0 LR1 {{ cr.weights }} ; ADD LR9 LR1 CR1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR9 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD {% if loop.first %}; INC LR5 2{% endif %} ;;
    {% for s in range(2) %}
    {% set lo = [128 * b, s * ow] | max %}
    {% set hi = [128 * (b + 1), (s + 1) * ow] | min %}
    {% if lo < hi %}{{ segment(b, s, lo, hi) }}{% endif %}
    {% endfor %}
    {{ store(cr.tail ~ '.L' if loop.last else full) }}
    {% endfor %}
{% else %}
    SET LR10 CR0 ;;
    {{ scalar_slot(0) }}
    {% if oh % 2 %}
    SET LR9 LR2 ;;
    INC LR9 {{ stride }} ;;
    BGE.S LR9 {{ cr.bounds }}.H odd_pair ;;
    {% endif %}
    {{ scalar_slot(1) }}
    {% if 2 * ow % 128 %}{{ store(cr.tail ~ '.L') }}{% endif %}
    {% if oh % 2 %}
    B pair_done ;;
odd_pair:
    {% if ow % 128 %}{{ store(cr.tail ~ '.H') }}{% endif %}
    {% if (2 * ow + 127) // 128 > (ow + 127) // 128 %}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    {% for i in range((2 * ow + 127) // 128 - (ow + 127) // 128) %}{{ store(full) }}{% endfor %}
    {% endif %}
pair_done:
    {% endif %}
{% endif %}
    INC LR2 {{ 2 * stride }} ; INC LR15 {{ 2 * stride * pitch }} ;;
    BLT.S LR2 {{ cr.bounds }}.H pair ;;
    ADD LR1 LR1 {{ cr.wstep }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.channels }}.L next_channel ;;
    SET LR12 CR0 ; ADD LR4 LR4 {{ cr.interior_end }} ;;
next_channel:
    BLT.S LR1 {{ cr.output_ends }} channel ;;
    HALT ;;
