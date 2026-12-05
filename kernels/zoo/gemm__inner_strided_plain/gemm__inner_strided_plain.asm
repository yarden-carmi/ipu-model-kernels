{% if k == 512 and in0_d2 == k and n == 256 and out0_d1 % 128 == 0 and out0_d2 == n %}
{% set ds = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set qs = cr.full ~ '.H' %}
{# Multiply across native token lanes. Preserve lane zero separately so its
   slot can hold twice the approximate row max, giving the E4 scratch encoder
   exponent headroom at the top of its range. Mask the guard out on the first
   transpose pass and rebuild token zero from the saved scalars at the end. #}
{% macro mac(i) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR3 1{% if i == 127 %} ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; DEC LR12 1 ; BNE LR12 CR1 outer_k{% else %} ; ADD LR2 LR2 {{ cr.stride }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
{% endmacro %}
{% macro output_pass(stage) %}
{% set last = stage == 6 %}
{% set src = 128 * (stage % 2) %}
{% set dst = 128 - src %}
{% set base = cr.out0 if last else cr.gathered %}
{% set step = 2 if last else 1 %}
{% set act = act_out0 | default('identity') if last else 'identity' %}
    SET LR2 LR0 ; SET LR6 LR0 ; SET LR5 {{ 'LR10' if last else 'LR0' }} ;;
{% if last %}    ADD LR5 LR5 LR9 ;; {% endif %}
    {{ 'INC LR2 127' if src else 'DEC LR2 1' }} ; INC LR6 64 ; {{ 'DEC LR5 ' ~ (step if last else 1) if last or dst == 0 else 'INC LR5 127' }} ;;
    SET LR12 LR5 ; LD.MULT R0 LR2 {{ cr.gathered }} ; INC LR2 1 ;;
    INC LR12 {{ 64 * step }} ; LD.MULT R1 LR2 {{ cr.gathered }} ; INC LR2 1 ;;
output_pass{{ stage }}:
{% for i in range(4) %}
    MULT.VE {{ 'LR1' if i % 2 else 'LR0' }} CR1 0 {{ 'LR13' if stage == 0 else 'LR0' }} {{ ds }} {{ qs }} ; ACC.STRIDE 64 {{ 'on_inv' if i >= 2 else 'on' }} off {{ 'LR14' if i % 2 else 'LR0' }}{% if i >= 2 %} ; LD.MULT R{{ i % 2 }} LR2 {{ cr.gathered }} ; INC LR2 1{% endif %}{% if i % 2 %} ; INC {{ 'LR12' if i == 3 else 'LR5' }} {{ step }} ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo if last else qs }} {{ base }} {{ 'LR12' if i == 3 else 'LR5' }}{% endif %}{% if i == 3 %} ; DEC LR6 1 ; BNE LR6 CR1 output_pass{{ stage }}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    INC LR1 128 ; SET LR10 CR0 ; SET LR14 CR0 ;;
    INC LR14 2 ; SET LR11 {{ cr.batchstep }} ; SET LR15 CR0 ;;
outer_block:
    SET LR4 LR0 ; SET LR9 LR0 ;;
    DEC LR4 1 ;;
outer_tile:
    LD.MULT R1 LR4 {{ cr.w }} ; INC LR4 1 ; SET LR5 LR0 ; SET LR13 LR1 ;;
    DEC LR5 1 ; SET LR6 LR0 ; DEC LR13 1 ;;
    INC LR6 127 ;;
outer_channel:
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; SUB LR2 LR8 {{ cr.stride }} ; SET LR12 LR0 ;;
    MULT.EE LR13 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR13 1 ; INC LR12 4 ;;
outer_k:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.stride }} ; SUB LR3 LR0 CR1 ;;
{% for i in range(32) %}{{ mac(i*4) }}{{ mac(i*4+1) }}{{ mac(i*4+2) }}{{ mac(i*4+3) }}{% endfor %}
    DEC LR4 1 ; INC LR5 1 ; ADD LR3 LR5 LR1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qs }} {{ cr.gathered }} LR5 ;;
    INC LR3 129 ; LD.MULT R0 LR5 {{ cr.gathered }} ; ACTIVATE.QUANTIZE identity {{ cr.tile_arg }}.L {{ qo }} {{ cr.gathered }} LR3 ;;
    MULT.VE LR0 {{ cr.pair_indices }} 0 LR0 {{ ds }} {{ qs }} ; AGG.MAX.FIRST LR0 {{ ds }} ;;
    MULT.VE LR0 {{ cr.tail }} 0 LR0 {{ ds }} {{ qs }} ; AGG.MAX LR0 {{ ds }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qs }} {{ cr.gathered }} LR5 ; BLT.S LR5 LR6 outer_channel ;;
    SET LR13 CR1 ;;
{% for stage in range(7) %}{{ output_pass(stage) }}{% endfor %}
    SET LR2 LR1 ; SET LR6 LR0 ; SET LR12 LR0 ;;
    ADD LR2 LR2 LR1 ; INC LR6 126 ;;
    LD.MULT R0 LR2 {{ cr.gathered }} ; SET LR3 LR0 ;;
    ADD LR5 LR10 LR9 ; SET LR13 LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qo }} ; ACC.RESHAPE LRD2 LRD12 7 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.gathered }} ;;
restore_lane:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qo }} ; ACC.RESHAPE LRD2 LRD12 7 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.gathered }} ; ADDBI LRD12 1 ; DEC LR6 1 ; BNE LR6 CR1 restore_lane ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qo }} ; ACC.RESHAPE LRD2 LRD12 7 ; ADDBI LRD12 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR5 ;;
    INC LR9 1 ; BLT.S LR9 CR1 outer_tile ;;
    ADD LR10 LR10 LR1 ;;
    ADD LR10 LR10 LR1 ; INC LR8 1 ; INC LR15 1 ; BLT.S LR15 {{ cr.lanes }} outer_block ;;
    SET LR15 LR0 ; SET LR8 LR11 ; ADD LR11 LR11 {{ cr.batchstep }} ;;
    DEC LR7 1 ; BNE LR7 CR1 outer_block ;;
    HALT ;;
{% elif k >= 128 and k <= 512 and k % 128 == 0 and in0_d2 >= 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro gather(step, next) %}
    MULT.VE LR4 CR1 0 LR4 {{ ds }} {{ q }} ; ACC.RESHAPE LRD0 LRD2 7{% if step %} ; ADDBI LRD2 1{% endif %}{% if next %} ; ADD LR12 LR12 {{ cr.stride }} ; LD.MULT R0 LR12 {{ cr.in0 }}{% endif %}
{%- endmacro %}
{% macro dot(suffix='') %}
    LD.MULT R0 LR14 {{ cr.w }} ; INC LR14 1 ; SET LR6 CR0 ;;
    MULT.VE LR4 CR1 0 LR4 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; INC LR14 1 ; LD.MULT R0 LR14 {{ cr.w }} ; DEC LR6 1 ;;
feature{{ suffix }}:
{% for slot in ['LR4', 'LR12', 'LR13', 'LR15'][:k // 128] %}
    MULT.RC.VV {{ slot }} R0 0 LR4 {{ ds }} {{ q }} ; AGG.SUM LR6 {{ ds }} ; LD.MULT R0 LR14 {{ cr.w }} ; INC LR14 1 {% if loop.first %}; INC LR6 1 {% endif %}{% if loop.last %}; BLT.S LR6 LR2 feature{{ suffix }} {% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro store(ds_out) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds_out }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR14 1
{% endmacro %}
{% if k == 512 and n == 256 and out0_d1 % 8 == 0 and in0_d2 >= 128 %}
{# Gather eight tokens at once, then join eight 16-feature strips per cyclic slot. #}
{% macro gather_strip(i) %}
    MULT.VE LR4 CR1 0 LR4 {{ ds }} {{ q }} ; ACC.RESHAPE LRD0 LRD2 0 {% if i != 0 %}; ADDBI LRD2 1 {% endif %}{% if i != 15 %}; ADD LR12 LR12 {{ cr.stride }} ; LD.MULT R0 LR12 {{ cr.in0 }} {% else %}; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.gathered }} LR13 ; DEC LR15 1 ; BNE LR15 CR1 octet_strip {% endif %} ;;
{% endmacro %}
{% macro join_strip(i) %}
    MULT.VE LR4 CR1 0 LR4 {{ ds }} {{ q }} ; ACC.RESHAPE {{ 'LRD2' if i % 2 else 'LRD0' }} LRD12 0 {% if i != 0 %}; ADDBI LRD12 8 {% endif %}{% if i % 2 and i != 15 %}; LD.MULT R0 LR14 {{ cr.gathered }} ; INC LR14 1 {% endif %}{% if i == 15 %}; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.gathered }} LR6 {% endif %} ;;
{% endmacro %}
{% macro token_slot(j) %}
    SET LR12 {{ cr.pair_indices }} ; SET LR13 {{ cr.pair_indices }} ; LD.MULT R0 LR14 {{ cr.gathered }} ; INC LR14 1 ;;
    ADDBI LRD12 4 ;;
    SET LR12 {{ cr.pair_indices }} ;;
{% for i in range(16) %}{{ join_strip(i) }}{% endfor %}
    LD.MULT.CYCLIC LR6 {{ cr.gathered }} LR15 {% if j != 0 %}; INC LR15 128 {% endif %} ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    DEC LR5 1 ;;
octet_batch:
    SET LR8 LR11 ; SET LR9 CR0 ;;
octet:
    SET LR0 {{ cr.pair_indices }} ; SET LR1 {{ cr.pair_indices }} ; SET LR12 LR8 ;;
    ADDBI LRD0 4 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    SET LR0 {{ cr.pair_indices }} ; DEC LR13 1 ; INC LR15 32 ;;
    ADDB LRD0 LR9 ; SUB LR12 LR12 {{ cr.stride }} ;;
octet_strip:
    SET LR2 {{ cr.tile_arg }} ; SET LR3 {{ cr.tile_arg }} ; LD.MULT R0 LR12 {{ cr.in0 }} ; ADD LR12 LR12 {{ cr.stride }} ;;
    ADDBI LRD2 64 ; INC LR13 1 ;;
    SET LR2 {{ cr.tile_arg }} ;;
{% for i in range(16) %}
    {{ gather_strip(i) }}
{% endfor %}
    SET LR10 CR0 ;;
octet_token:
    SET LR0 {{ cr.pair_indices }} ; SET LR1 {{ cr.pair_indices }} ; SET LR6 CR0 ;;
    ADDBI LRD0 4 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    SET LR0 {{ cr.pair_indices }} ; INC LR6 32 ; DEC LR14 1 ;;
    ADDB LRD0 LR10 ;;
    SET LR2 LR0 ; SET LR3 LR1 ;;
    ADDBI LRD2 8 ;;
{% for j in range(4) %}{{ token_slot(j) }}{% endfor %}
    SET LR12 CR0 ; SET LR14 CR0 ; SET LR2 {{ cr.lanes }} ;;
    INC LR12 128 ; DEC LR14 1 ; DEC LR2 1 ;;
    ADD LR13 LR12 LR12 ;;
{% for t in range(2) %}
    {{ dot('oct' ~ t) }}
    {{ store(cr.full) }} ;;
{% endfor %}
    INC LR10 16 ;;
    BLT.S LR10 LR2 octet_token ;;
    INC LR9 8 ;;
    BNE LR9 {{ cr.lanes }} octet_next ;;
    SET LR9 CR0 ; INC LR8 1 ;;
octet_next:
    SUB LR6 LR8 LR11 ;;
{% for i in range(7) %}ADD LR6 LR6 LR6 ;;{% endfor %}
    ADD LR6 LR6 LR9 ;;
    BNE LR6 {{ cr.batchrows }} octet ;;
    ADD LR11 LR11 {{ cr.batchstep }} ; DEC LR7 1 ;;
    BNE LR7 CR0 octet_batch ;;
    HALT ;;
{% elif out0_d1 % 2 == 0 %}
{# Gather two adjacent tokens into the two halves of each scratch row.
   The stride unit then selects and joins the halves belonging to one token. #}
{% macro assemble(slot, parity) %}
    LD.MULT R0 LR13 {{ cr.gathered }} ; INC LR13 1 ; SET LR6 CR0 ;;
    MULT.VE LR4 CR1 0 LR4 {{ ds }} {{ q }} ; ACC.STRIDE 64 off {{ parity }} LR6 ; LD.MULT R0 LR13 {{ cr.gathered }} ; INC LR13 1 ;;
    MULT.VE LR4 CR1 0 LR4 {{ ds }} {{ q }} ; ACC.STRIDE 64 off {{ parity }} LR6 ; INC LR6 2 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.gathered }} LR4 ;;
    LD.MULT.CYCLIC LR4 {{ cr.gathered }} {{ slot }} ;;
{% endmacro %}
{% macro emit_row(id, parity) %}
    SET LR13 CR0 ; SET LR12 CR0 ; SET LR15 CR0 ;;
    INC LR12 128 ; SET LR14 CR0 ; SET LR3 {{ cr.tile_arg }} ;;
    ADD LR15 LR12 LR12 ; DEC LR14 1 ;;
    ADD LR2 LR15 LR12 ;;
    {{ assemble('LR4', parity) }}
    {% if k >= 256 %}{{ assemble('LR12', parity) }}{% endif %}
    {% if k >= 384 %}{{ assemble('LR15', parity) }}{% endif %}
    {% if k >= 512 %}{{ assemble('LR2', parity) }}{% endif %}
    {# LR13 is free once the scratch reads finish; move cyclic offsets into dot's slots. #}
    SET LR13 LR15 ; SET LR15 LR2 ;;
tile{{ id }}:
    SET LR2 {{ cr.lanes }} ;;
    DEC LR2 {{ 2 if k == 128 else 1 }} ;;
    {{ dot(id) }}
    DEC LR3 1 ; BEQ LR3 CR1 last_tile{{ id }} ;;
    {{ store(cr.full) }} ; B tile{{ id }} ;;
last_tile{{ id }}:
    {{ store(cr.tail) }} ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    DEC LR5 1 ;;
batch:
    SET LR8 LR11 ; SET LR9 CR0 ; SET LR0 CR0 ;;
    SET LR1 {{ cr.pair_indices }} ;;
pair:
    SET LR12 LR8 ; SET LR13 CR0 ; SET LR10 CR0 ;;
    INC LR10 {{ k // 64 }} ; SET LR6 {{ cr.pair_indices }} ;;
{% for i in range(6) %}
    ADD LR6 LR6 LR6 ;;
{% endfor %}
gather_half:
    SET LR2 CR0 ; SET LR3 LR6 ; SET LR14 CR0 ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ; INC LR14 62 ;;
    MULT.VE LR4 CR1 0 LR4 {{ ds }} {{ q }} ; ACC.RESHAPE LRD0 LRD2 6 ; LD.MULT R0 LR12 {{ cr.in0 }} ; ADD LR12 LR12 {{ cr.stride }} ;;
gather_pair:
    MULT.VE LR4 CR1 0 LR4 {{ ds }} {{ q }} ; ACC.RESHAPE LRD0 LRD2 6 ; LD.MULT R0 LR12 {{ cr.in0 }} ; ADDBI LRD2 1 ; ADD LR12 LR12 {{ cr.stride }} ; DEC LR14 1 ; BNE LR14 CR1 gather_pair ;;
    MULT.VE LR4 CR1 0 LR4 {{ ds }} {{ q }} ; ACC.RESHAPE LRD0 LRD2 6 ; ADDBI LRD2 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.gathered }} LR13 ; INC LR13 1 ; ADD LR12 LR12 {{ cr.stride }} ;;
    BNE LR13 LR10 gather_half ;;
    {{ emit_row('a', 'on') }}
    {{ emit_row('b', 'on_inv') }}
    ADDBI LRD0 2 ; INC LR9 2 ;;
    BNE LR9 {{ cr.lanes }} pair_next ;;
    SET LR0 CR0 ; SET LR1 {{ cr.pair_indices }} ; SET LR9 CR0 ;;
    INC LR8 1 ;;
pair_next:
    {# Each input row base plus lane index determines the token within the batch. #}
    SUB LR6 LR8 LR11 ;;
{% for i in range(7) %}
    ADD LR6 LR6 LR6 ;;
{% endfor %}
    ADD LR6 LR6 LR9 ;;
    BNE LR6 {{ cr.batchrows }} pair ;;
    ADD LR11 LR11 {{ cr.batchstep }} ; DEC LR7 1 ;;
    BNE LR7 CR0 batch ;;
    HALT ;;
{% else %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    DEC LR5 1 ;;
batch:
    SET LR8 LR11 ; SET LR10 {{ cr.batchrows }} ; SET LR9 CR0 ;;
    SET LR0 CR0 ; SET LR1 CR0 ;;
row:
    SET LR12 LR8 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
gather_chunk:
    LD.MULT R0 LR12 {{ cr.in0 }} ; SET LR2 CR0 ; SET LR3 CR0 ; SET LR14 LR15 ;;
    {{ gather(false, true) }} ; DEC LR14 2 ;;
gather_middle:
    {{ gather(true, true) }} ; DEC LR14 1 ; BNE LR14 CR1 gather_middle ;;
    {{ gather(true, false) }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.gathered }} LR4 ;;
    LD.MULT.CYCLIC LR4 {{ cr.gathered }} LR13 ; ADD LR12 LR12 {{ cr.stride }} ;;
    INC LR13 128 ;;
{% if k > 128 %}
    {# Compare against the end index, formed by repeated doubling/addition. #}
    SET LR6 LR15 ;;
{% for j in range(k // 128 - 1) %}
    ADD LR6 LR6 LR15 ;;
{% endfor %}
    BNE LR13 LR6 gather_chunk ;;
{% endif %}
    SET LR12 LR15 ; ADD LR13 LR15 LR15 ; SET LR14 CR0 ;;
    ADD LR15 LR13 LR15 ; SET LR3 {{ cr.tile_arg }} ; DEC LR14 1 ;;
tile:
    SET LR2 {{ cr.lanes }} ;;
    DEC LR2 {{ 2 if k == 128 else 1 }} ;;
    {{ dot() }}
    DEC LR3 1 ; BEQ LR3 CR1 last_tile ;;
    {{ store(cr.full) }} ; B tile ;;
last_tile:
    {{ store(cr.tail) }} ;;
    ADDBI LRD0 1 ; INC LR9 1 ; DEC LR10 1 ;;
    BNE LR9 {{ cr.lanes }} next_row ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    INC LR8 1 ;;
next_row:
    BNE LR10 CR0 row ;;
    ADD LR11 LR11 {{ cr.batchstep }} ; DEC LR7 1 ;;
    BNE LR7 CR0 batch ;;
    HALT ;;
{% endif %}
{% else %}
{% macro mac(last) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; ADD LR2 LR2 {{ cr.stride }} {% if last %}; DEC LR1 1 ; BNE LR1 CR1 inner{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR14 CR0 ; SET LR5 CR0 ;;
    SET LR11 LR7 ;;
batch:
    SET LR8 LR14 ; SET LR9 CR0 ; SET LR10 {{ cr.batchrows }} ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tile_arg }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 LR8 ; SET LR1 LR15 ;;
inner:
{% for i in range(32) %}{{ mac(i == 31) }}{% endfor %}
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR9 1 ; DEC LR10 1 ;;
    INC LR5 1 ; BNE LR9 {{ cr.lanes }} next_row ;;
    SET LR9 CR0 ; INC LR8 1 ;;
next_row:
    BNE LR10 CR0 row ;;
    ADD LR14 LR14 {{ cr.batchstep }} ; DEC LR11 1 ;;
    BNE LR11 CR0 batch ;;
    HALT ;;
{% endif %}
