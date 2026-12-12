{% set qw = cr.qf_in0 ~ '.L' %}
{% set step = 8 if in1_d3 % 8 == 0 else 4 if in1_d3 % 4 == 0 else 2 if in1_d3 % 2 == 0 else 1 %}
{% set mask = 8 - step %}
{% set chunks = (s0_k + 127) // 128 %}
{% set cap = [out0_d2, 128 // out0_d3] | min %}
{% set pack = cap if out0_d2 % cap == 0 else 1 %}
{% set tiles = out0_d2 // pack %}
{% set live = out0_d3 * pack %}
{% set rpack = 256 // in1_d3 %}
{% set group = rpack * in1_d3 %}
{% set straight = tiles <= 16 and live // step <= 32 and tiles * (live // step + 7) + 38 * chunks <= 455 %}
{% macro integer(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for shift in [24,16,8,0] %}
{% if value // (2 ** (shift+8)) %}
{% for bit in range(8) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% endif %}
{% if (value // (2 ** shift)) % 256 %}
    INC {{ reg }} {{ (value // (2 ** shift)) % 256 }} ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro mac(next, branch='') %}
    MULT.RC.VE LR4 LR3 0 LR4 {{ cr.dsout }}.L {{ qw }} ; ACC.ADD ; INC LR3 1{% if next %} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR4 ; ADD LR1 LR1 {{ cr.tiles }}{% endif %}{{ branch }} ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ; SET LR11 CR0 ;;
batch:
    SET LR10 CR0 ;;
plane:
    SET LR7 LR6 ; SET LR12 LR8 ; ADD LR11 LR11 {{ cr.tiles }} ;;
    SET LR9 CR0 ; SET LR13 CR0 ;;
tile:
{% if straight %}
    SET LR15 LR9 ; INC LR9 1 ;;
{% for t in range(tiles - 1) %}
    BEQ LR15 CR0 residual_{{ t }} ; DEC LR15 1 ;;
{% endfor %}
{% for t in [tiles - 1] + (range(tiles - 1) | list) %}
{% set initial = (t * live // group) * 2 + (t * live % group) // 128 %}
{# Split the tile only at physical row boundaries. For an eight-lane
   reshape, overlap the last two windows of a short row tail if needed. #}
{% set plan = namespace(cuts=[0], wide=step == 4) %}
{% for i in range(1, live // step) %}
{% set p = t * live + i * step %}
{% if p % group == 0 or p % group == 128 %}
{% set plan.cuts = plan.cuts + [i * step] %}
{% endif %}
{% endfor %}
{% set plan.cuts = plan.cuts + [live] %}
{% for cut in plan.cuts[1:] %}
{% if cut - plan.cuts[loop.index0] < 8 %}{% set plan.wide = false %}{% endif %}
{% endfor %}
{% set width = 8 if plan.wide else step %}
{% set plan.moves = [] %}
{% for end in plan.cuts[1:] %}
{% set start = plan.cuts[loop.index0] %}
{% set n = (end - start + width - 1) // width %}
{% for i in range(n) %}
{% set plan.moves = plan.moves + [[([start + i * width, end - width] | min), loop.last]] %}
{% endfor %}
{% endfor %}
residual_{{ t }}:
    SET LR12 LR8 ; SET LR0 {{ cr.indexlo }} ; SET LR1 {{ cr.indexhi }} ;;
{% if plan.wide %}
    ADDBI LRD0 4 ;;
    SET LR0 {{ cr.indexhi }} ;;
{% endif %}
    SET LR2 LR0 ; SET LR3 LR1 ; LD.MULT R0 LR12 {{ cr.in1 }}{% if initial %} ; INC LR12 {{ initial }}{% endif %} ;;
{% for dst, last_in_row in plan.moves %}
{% set prevdst = plan.moves[loop.index0 - 1][0] if not loop.first else 0 %}
{% set pos = t * live + dst %}
{% set prev = (t * live + prevdst) % group % 128 if not loop.first else 0 %}
{% set src = pos % group % 128 %}
    MULT.VE LR4 CR1 0 LR4 {{ cr.dsout }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD0 LRD2 {{ 8 - width }}{% if src != prev %} ; ADDBI LRD0 {{ src - prev }}{% endif %}{% if dst != prevdst %} ; ADDBI LRD2 {{ dst - prevdst }}{% endif %}{% if last_in_row and not loop.last %} ; INC LR12 1 ; LD.MULT R0 LR12 {{ cr.in1 }}{% endif %} ;;
{% endfor %}
{% if not loop.last %}
    B residual_done ;;
{% endif %}
{% endfor %}
{% else %}
    SET LR14 CR0 ; LD.MULT R0 LR12 {{ cr.in1 }} ;;
residual:
    SET LR0 {{ cr.indexlo }} ; SET LR1 {{ cr.indexhi }} ;;
    SET LR2 LR0 ; SET LR3 LR1 ;;
    MULT.VE LR4 CR1 0 LR4 {{ cr.dsout }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD0 LRD2 {{ mask }} ; ADDB LRD0 LR13 ; ADDB LRD2 LR14 ; INC LR9 {{ step }} ;;
    INC LR13 {{ step }} ; INC LR14 {{ step }} ; BGE.S LR9 {{ cr.group }} group_end ;;
    BLT.S LR13 {{ cr.rowlen }} residual_check ;;
    INC LR12 1 ; SET LR13 CR0 ; B reload_residual ;;
group_end:
    INC LR12 1 ; SET LR13 CR0 ; SET LR9 CR0 ;;
reload_residual:
    BEQ LR14 {{ cr.live }} residual_done ;;
    LD.MULT R0 LR12 {{ cr.in1 }} ; B residual ;;
residual_check:
    BLT.S LR14 {{ cr.live }} residual ;;
{% endif %}
residual_done:
    LD.MULT R0 LR10 {{ cr.w }} ; SUB LR1 LR7 {{ cr.tiles }} ; SET LR0 LR10 ;;
    MULT.VE LR4 CR1 0 LR4 {{ cr.dsout }}.L {{ qw }} ; ACC.ADD ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR4 ; ADD LR1 LR1 {{ cr.tiles }} ;;
{% for chunk in range(chunks) %}
{% set count = [128, s0_k - chunk * 128] | min %}
    SET LR3 CR0 ; LD.MULT R0 LR0 {{ cr.w }} ; INC LR0 1 ;;
    DEC LR3 1 ;;
{% if count > 1 %}
{% if count <= 32 %}
{% for i in range(count - 1) %}
    {{ mac(true) }}
{% endfor %}
{% else %}
    SET LR15 CR0 ;;
    INC LR15 {{ count - 3 }} ;;
mac_{{chunk}}:
    {{ mac(true, ' ; BLT.S LR3 LR15 mac_' ~ chunk) }}
{% endif %}
{% endif %}
    {{ mac(not loop.last) }}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsout }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; INC LR7 1 ;;
    BLT.S LR5 LR11 tile ;;
    {{ integer('LR15', 2 * ((in1_d2 + rpack - 1) // rpack)) }}
    ADD LR8 LR8 LR15 ; ADD LR10 LR0 CR1 ;;
    {{ integer('LR15', s0_n * (chunks + 1)) }}
    BLT.S LR10 LR15 plane ;;
    {{ integer('LR15', s0_k * tiles) }}
    ADD LR6 LR6 LR15 ;;
    {{ integer('LR15', out0_d0 * out0_d1 * tiles) }}
    BLT.S LR5 LR15 batch ;;
    HALT ;;
