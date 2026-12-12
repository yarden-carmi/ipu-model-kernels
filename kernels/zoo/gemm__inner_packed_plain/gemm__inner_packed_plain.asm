{% set paired = bias and n <= 64 %}
{% set narrow_dot = not bias and k <= 128 and n > 128 and 0 < n % 128 <= [k, 64]|min and (n + 127) // 128 <= 32 %}
{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{ cr.w if bias else cr.direct }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(idx, src, mode='ADD', ds=cr.full) %}MULT.RC.VE {{ idx }} {{ src }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.{{ mode }}{% endmacro %}
{% macro store(ds) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1{% endmacro %}
{% macro next_input() %}LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.pitch }}{% endmacro %}
{# The paired weight rows contain two taps in each precision plane.
   Pipeline the loads around those four products, and store in the final MAC. #}
{% macro pixels(label, end) %}
    SET LR13 CR0 ; SET LR3 CR0 ; SUB LR2 LR8 {{ cr.pitch }} ;;
    INC LR13 {{ end - 1 }} ; DEC LR3 1 ;;
{{ label }}:
    {{ mac('LR0', 'CR1', 'ADD.FIRST', cr.tail) }} ; {{ next_input() }} ; INC LR3 1 ;;
    {{ mac('LR10', 'CR1', ds=cr.tail) }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% for p in range(k // 2) %}
    {{ mac('LR0', 'LR3', ds=cr.tail) }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR1 ; INC LR4 1 ;;
    {{ mac('LR1', 'LR3', ds=cr.tail) }} ; {{ next_input() }} ;;
    {{ mac('LR10', 'LR3', ds=cr.tail) }}{% if not loop.last %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endif %} ;;
    {{ mac('LR6', 'LR3', ds=cr.tail) }}{% if loop.last %} ; {{ store(cr.tail) }} ; SUB LR2 LR8 {{ cr.pitch }} ; SET LR4 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; BLT.S LR3 LR13 {{ label }}{% else %} ; {{ next_input() }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% if bias and n <= 64 and k <= 32 and k % 2 == 0 %}
{% set pack = [in0_d2, 128 // in0_d3] | min %}
{% set blocks = in0_d2 // pack %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR6 LR1 ; DEC LR5 1 ;;
    INC LR10 {{ n }} ; INC LR6 {{ n }} ; SET LR4 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
packed_batch:
    SET LR8 LR9 ; SET LR12 CR0 ;;
    INC LR12 {{ blocks }} ;;
packed_row:
    {{ pixels('packed_pixel', pack * in0_d3) }}
    INC LR8 1 ; DEC LR12 1 ; BNE LR12 CR1 packed_row ;;
{% if in0_d2 % pack %}
    {{ pixels('partial_pixel', (in0_d2 % pack) * in0_d3) }}
{% endif %}
    ADD LR9 LR9 {{ cr.batch_pitch }} ; DEC LR14 1 ; BNE LR14 CR1 packed_batch ;;
    HALT ;;
{% else %}
{% macro pair(count, final=false) %}
    {{ mac('LR0', 'LR3', ds=cr.tail) }} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR1 ; SET LR6 LR1 {% if count == 2 %}; SET LR10 CR0{% endif %} ;;
    {{ mac('LR1', 'LR3', ds=cr.tail) }} {% if count == 2 %}; {{ next_input() }}{% else %}; {{ store(cr.tail) }}{% endif %} ;;
{% if count == 2 %}
    {{ mac('LR10', 'LR3', ds=cr.tail) }} ; INC LR10 {{ n }} ; INC LR6 {{ n }} ; {{ load_weight() }} ;;
    {{ mac('LR6', 'LR3', ds=cr.tail) }} ; SET LR10 CR0 {% if final %}; {{ store(cr.tail) }}{% else %}; {{ next_input() }} ; DEC LR7 1 ; BNE LR7 CR1 pairs{% endif %} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    DEC LR5 1 ;;
{% if not bias and k <= 128 and (n + 127) // 128 <= 32 %}
    SET LR10 CR0 ;;
    DEC LR10 1 ;;
{% endif %}
batch:
    SET LR8 LR9 ; SET LR11 CR0 ; SET LR12 {{ cr.in0_d2 }} ;;
row:
    SET LR13 LR15 {% if not bias and k <= 128 %}; SET LR4 {{ cr.k }}{% endif %} ;;
pixel:
{% if not bias and k <= 128 %}
    SUB LR2 LR8 {{ cr.pitch }} ; SET LR3 LR11 ; SET LR7 {% if (n + 127) // 128 <= 32 %}LR10{% else %}CR0{% endif %} ;;
    {% if (n + 127) // 128 > 32 %}DEC LR7 1 ; {% endif %}DEC LR4 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.pitch }} ;;
{% if k > 1 %}
gather:
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.full }}.L ; INC LR7 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.pitch }} ; DEC LR4 1 ; BNE LR4 CR1 gather ;;
{% endif %}
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.full }}.L ; INC LR7 1 ; SET LR6 LR5 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
    LD.MULT R0 LR6 {{ cr.out0 }} ; SET LR4 CR0 ;;
{% if (n + 127) // 128 <= 32 %}
{% for t in range((n + 127) // 128) %}
{% if loop.last and narrow_dot %}
    {# Reuse the gathered pixel, but put taps rather than output channels on
       the lanes for the short tile. The preceding store prefetched its first row. #}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR7 LR10 ;;
{% for group in range(((n % 128) + 31) // 32) %}
{% for lane in range([32, n % 128 - group * 32]|min) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR7 1 {% if group * 32 + lane + 1 < n % 128 %}; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.direct }} LR0{% endif %} ;;
{% endfor %}
{% endfor %}
    INC LR4 1 ; {{ store(cr.tail) }} ; LD.MULT.CYCLIC LR4 {{ cr.direct }} LR0 ;;
{% else %}
{% if loop.first %}
    LD.MULT.CYCLIC LR4 {{ cr.direct }} LR0 ;;
{% endif %}
    INC LR4 1 ; SET LR7 LR10 {% if k > 1 %}; SET LR2 {{ cr.k }}{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.direct }} LR0 ;;
{% if k > 1 %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.direct }} LR0 ; DEC LR2 2 ;;
{% if k > 2 %}
fast_channel_{{ t }}:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.direct }} LR0 ; DEC LR2 1 ; BNE LR2 CR1 fast_channel_{{ t }} ;;
{% endif %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ;;
{% else %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ; INC LR4 1 ;;
{% endif %}
    {{ store(cr.tail if loop.last else cr.full) }} ; LD.MULT.CYCLIC LR4 {{ cr.direct }} LR0 ;;
{% endif %}
{% endfor %}
{% else %}
    SET LR6 {{ cr.tiles }} ;;
fast_tile:
    LD.MULT.CYCLIC LR4 {{ cr.direct }} LR0 ;;
    INC LR4 1 ; SET LR7 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.direct }} LR0 ;;
    DEC LR7 1 ;;
{% if k > 1 %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.direct }} LR0 ; SET LR2 {{ cr.k }} ;;
    DEC LR2 2 ;;
{% if k > 2 %}
fast_channel:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.direct }} LR0 ; DEC LR2 1 ; BNE LR2 CR1 fast_channel ;;
{% endif %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ;;
{% else %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ;;
{% endif %}
    DEC LR6 1 ; INC LR4 1 ; BEQ LR6 CR1 fast_last ;;
    {{ store(cr.full) }} ; B fast_tile ;;
fast_last:
    {{ store(cr.tail) }} ; LD.MULT.CYCLIC LR4 {{ cr.direct }} LR0 ;;
{% endif %}
{% else %}
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ; SET LR3 LR11 ;;
    DEC LR4 1 {% if paired %}; SET LR10 CR0{% endif %} ;;
    {{ load_weight() }} {% if paired %}; INC LR10 {{ n }}{% endif %} ;;
tile:
{% if paired %}
    SUB LR2 LR8 {{ cr.pitch }} ; SET LR7 {{ cr.pair_groups }} ;;
    {{ mac('LR0', 'CR1', 'ADD.FIRST') }} ; {{ next_input() }} ;;
    {{ mac('LR10', 'CR1') }} ; {{ load_weight() }} ;;
{% if k > 2 %}
pairs:
    {{ pair(2) }}
{% endif %}
    {{ pair((k - 1) % 2 + 1, true) }}
    {% if (k - 1) % 2 + 1 == 1 %}{{ load_weight() }} ;;{% endif %}
{% else %}
{% if bias and n > 128 and 0 < n % 128 <= 64 and k % 2 == 0 %}
    BEQ LR6 CR1 packed_last ;;
{% endif %}
    SUB LR2 LR8 {{ cr.pitch }} ; SET LR7 {{ cr.k }} ;;
{% if bias %}
    {{ mac('LR0', 'CR1', 'ADD.FIRST') }} ; {{ load_weight() }} ;;
    {{ mac('LR0', 'CR1') }} ; {{ load_weight() }} ;;
{% else %}
    {{ load_weight() }} ;;
    {{ next_input() }} ;;
    {{ mac('LR0', 'LR3', 'ADD.FIRST') }} ; {{ load_weight() }} ; DEC LR7 1 ;;
    BEQ LR7 CR0 finished_channel ;;
{% endif %}
channel:
    {{ next_input() }} ;;
{% if bias %}
    {{ mac('LR0', 'LR3') }} ; {{ load_weight() }} ;;
{% endif %}
    {{ mac('LR0', 'LR3') }} ; {{ load_weight() }} ; DEC LR7 1 ; BNE LR7 CR1 channel ;;
finished_channel:
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    {{ store(cr.full) }} ; B tile ;;
last_tile:
    {{ store(cr.tail) }} ;;
{% if bias and n > 128 and 0 < n % 128 <= 64 and k % 2 == 0 %}
    B packed_done ;;
packed_last:
    SUB LR2 LR8 {{ cr.pitch }} ; SET LR10 CR0 ; SET LR6 LR1 ;;
    INC LR10 {{ n % 128 }} ; INC LR6 {{ n % 128 }} ; SET LR7 {{ cr.pair_groups }} ;;
    {{ mac('LR0', 'CR1', 'ADD.FIRST', cr.tail) }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR1 ; INC LR4 1 ;;
    {{ mac('LR10', 'CR1', ds=cr.tail) }} ; {{ next_input() }} ;;
packed_pairs:
    {{ mac('LR1', 'LR3', ds=cr.tail) }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR6', 'LR3', ds=cr.tail) }} ; {{ next_input() }} ;;
    {{ mac('LR0', 'LR3', ds=cr.tail) }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR1 ; INC LR4 1 ;;
    {{ mac('LR10', 'LR3', ds=cr.tail) }} ; {{ next_input() }} ; DEC LR7 1 ; BNE LR7 CR1 packed_pairs ;;
    {{ mac('LR1', 'LR3', ds=cr.tail) }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR6', 'LR3', ds=cr.tail) }} ; {{ next_input() }} ;;
    {{ mac('LR0', 'LR3', ds=cr.tail) }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR1 ; INC LR4 1 ;;
    {{ mac('LR10', 'LR3', ds=cr.tail) }} ; {{ store(cr.tail) }} ;;
packed_done:
{% endif %}
{% endif %}
{% endif %}
    INC LR11 1 ; DEC LR13 1 {% if not bias and k <= 128 %}; SET LR4 {{ cr.k }}{% endif %} ; BNE LR13 CR1 pixel ;;
    DEC LR12 1 ; BEQ LR12 CR1 next_batch ;;
    BNE LR11 {{ cr.packed_width }} row ;;
    SET LR11 CR0 ; INC LR8 1 ; B row ;;
next_batch:
    ADD LR9 LR9 {{ cr.batch_pitch }} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;
{% endif %}
