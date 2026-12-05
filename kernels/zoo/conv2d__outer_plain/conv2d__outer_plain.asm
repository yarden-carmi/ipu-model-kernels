{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set panels = in0_d1 // 42 %}
{% set tail = in0_d1 % 42 %}
{% set edge_ds = cr.edge_ds ~ '.L' if in0_d2 in [16, 32, 64, 128] else none %}
{% set pipelined = in0_d3 == out0_d3 and in0_d3 >= 2 and panels <= 10 %}
{% set shared = in0_d2 == 128 and out0_d2 == 128 and in0_d3 == out0_d3 and in0_d3 % 2 == 0 and in0_d1 <= 168 %}
{% if shared %}{% set edge_ds = full %}{% endif %}

{# Three vertical taps read the same input slot. The last tap of each
   nonfinal channel replaces that slot with the next channel's row. #}
{% macro taps(prefetch, tag, idx='LR7', src=cr.in0, step=cr.in0_d3) %}
    MULT.RC.VE LR9 {{ idx }} 0 LR11 {{ full }} {{ qi }} ; ACC.ADD ; INC {{ idx }} 1 ;;
    MULT.RC.VE LR13 {{ idx }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC {{ idx }} 1{% if not edge_ds %} ; LD.MULT.CYCLIC LR6 {{ cr.edge_tap }} LR15{% endif %} ;;
    {% if edge_ds %}MULT.RC.VE LR10 {{ idx }} 0 LR12 {{ edge_ds }} {{ qi }}{% else %}MULT.RC.VE LR15 {{ idx }} 0 LR0 {{ full }} {{ qi }}{% endif %} ; ACC.ADD ; INC {{ idx }} 1 ; ADD LR6 LR6 {{ step }}{% if prefetch %} ; LD.MULT.CYCLIC LR6 {{ src }} LR13 ; BLT.S {{ idx }} LR8 {{ tag }}{% endif %} ;;
{% endmacro %}

{# A panel's last channel has no backedge. Its first tap loads the
   next panel's weights into the other R register; the remaining taps
   set up the next loop and prefetch its first input. #}
{% macro stream(count, bank, tag, next_count, next_x, src=cr.in0, step=cr.in0_d3) %}
{% set idx = 'LR14' if bank else 'LR7' %}
{% if count > 1 %}
stream_{{ tag }}:
    {{ taps(true, 'stream_' ~ tag, idx, src, step) }}
{% endif %}
    MULT.RC.VE LR9 {{ idx }} 0 LR11 {{ full }} {{ qi }} ; ACC.ADD ; INC {{ idx }} 1{% if next_count %} ; INC LR5 1 ; SET LR8 LR12 ; LD.MULT R{{ 1-bank }} LR5 {{ cr.weights }}{% endif %} ;;
    MULT.RC.VE LR13 {{ idx }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC {{ idx }} 1{% if not edge_ds %} ; LD.MULT.CYCLIC LR6 {{ cr.edge_tap }} LR15{% endif %}{% if next_count %} ; INC LR8 {{ [0,128 * (1-bank) + next_count * 3 - 4]|max }} ; {{ 'SET LR7 LR12' if bank else 'SET LR14 LR1' }}{% endif %} ;;
    {% if edge_ds %}MULT.RC.VE LR10 {{ idx }} 0 LR12 {{ edge_ds }} {{ qi }}{% else %}MULT.RC.VE LR15 {{ idx }} 0 LR0 {{ full }} {{ qi }}{% endif %} ; ACC.ADD ; INC {{ idx }} 1{% if next_count %} ; {{ 'ADD LR6 LR2 CR1' if next_x == 1 else ('SET LR6 LR2' if next_x == 0 else 'ADD LR6 LR6 ' ~ step) }} ; LD.MULT.CYCLIC LR6 {{ src }} LR13{% else %} ; INC LR5 1{% endif %} ;;
{% endmacro %}

{% macro column(tag, xs) %}
{% set sizes = [42] * panels + ([tail] if tail else []) %}
{% set n = sizes|length %}
{% set end = cr.direct_end if shared else cr.weight_rows %}
{% set skip = 'INC LR5 ' ~ n if shared else 'ADD LR5 LR5 ' ~ cr.x_rows %}
{% if xs[0] == 0 %}
    SET LR4 LR2 ; {{ skip }} ;;
{% else %}
    SET LR4 LR2 ;;
    DEC LR4 1 ;;
{% endif %}
output_{{ tag }}:
{% if bias %}
    {% if xs[0] == 0 and not shared %}SUB LR6 LR5 {{ cr.x_rows }} ;{% endif %}
    SET LR7 LR12 ; SET LR8 LR12 ;;
    {% if xs[0] == 0 and shared %}SET LR6 LR5 ;; DEC LR6 {{ n }} ;;{% endif %}
    LD.MULT.CYCLIC {{ 'LR6' if xs[0] == 0 else 'LR5' }} {{ cr.weights }} LR13 ;;
{% else %}
    SET LR7 LR12 ; SET LR8 LR12 ; SET LR6 LR4 ;;
{% endif %}
    MULT.RC.VE LR13 {{ 'CR1' if bias else 'CR0' }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; INC LR8 {{ [0, 3 * sizes[0] - 4]|max }} ; LD.MULT R0 LR5 {{ cr.weights }}{% if bias %} ; SET LR6 LR4{% endif %} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR13 ;;
{% for x in xs %}
{% set xi = loop.index0 %}
{% for count in sizes %}
    {{ stream(count, (xi*n+loop.index0)%2, tag ~ '_' ~ xi ~ '_' ~ loop.index0, sizes[loop.index] if not loop.last else (sizes[0] if xi+1 < xs|length else 0), xs[xi+1] if loop.last and xi+1 < xs|length else 2) }}
{% endfor %}
{% endfor %}
{% if xs[-1] == 0 %}
    {{ skip }} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    ADD LR3 LR3 {{ cr.out0_d3 }} ;{% if xs[0] == 0 %} BGE.S LR5 {{ end }} next_column_{{ tag }}{% else %} BLT.S LR5 {{ end }} output_{{ tag }}{% endif %} ;;
{% if xs[0] == 0 %}
    {{ skip }} ; B output_{{ tag }} ;;
next_column_{{ tag }}:
{% endif %}
{% endmacro %}

{% macro panel(count, tag) %}
    LD.MULT R0 LR5 {{ cr.weights }} ; SET LR7 CR0 ; SET LR8 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR13 ; INC LR5 1 ; DEC LR7 1{% if count > 2 %} ; INC LR8 {{ count * 3 - 5 }}{% endif %} ;;
{% if count > 1 %}
mac_{{ tag }}:
    {{ taps(true, 'mac_' ~ tag) }}
{% endif %}
    {{ taps(false, tag) }}
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ; SET LR11 CR1 ; DEC LR12 1 ;;
    SET LR9 LR13 ; SET LR10 LR13 ;;
    DEC LR9 1 ; INC LR10 1 ;;
{% if not edge_ds %}
    {# For a height that is not a hardware partition width, mask just
       the positive vertical shift, once per input row. #}
    SET LR15 LR13 ; SET LR4 CR0 ; SET LR5 {{ cr.weight_rows }} ;;
    INC LR15 128 ; LD.MULT R0 LR5 {{ cr.weights }} ;;
prepare_edge:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR13 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ qi }} {{ cr.edge_tap }} LR4 ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.direct_end }} prepare_edge ;;
{% endif %}
{% if shared %}
{# For adjacent outputs with input columns a,b,c,d, share M*(b-c)
   across the tail channels. The left output uses L*a+(R+M)*c+s;
   the right uses (L+M)*b+R*d-s. Prefix channels remain direct.
   Preserve the shared accumulator across outputs as high + residual. #}
{% set common = [in0_d1, 22]|min %}
{% set rest = in0_d1 - common %}
{% set whole_sizes = [42] * panels + ([tail] if tail else []) %}
{% set rest_sizes = [42] * (rest // 42) + ([rest % 42] if rest % 42 else []) %}
{% set mixed_sizes = rest_sizes + [common] %}
{% macro shared_bank(tag, sizes, src=cr.in0, step=cr.in0_d3) %}
{% if sizes %}
    LD.MULT R0 LR5 {{ cr.weights }} ; SET LR7 LR12 ; SET LR8 LR12 ;;
    LD.MULT.CYCLIC LR6 {{ src }} LR13 ; INC LR8 {{ 3 * sizes[0] - 4 if sizes[0] > 1 else 0 }} ;;
{% for count in sizes %}
    {{ stream(count, loop.index0 % 2, tag ~ loop.index0, sizes[loop.index] if not loop.last else 0, 2, src, step) }}
{% endfor %}
{% endif %}
{% endmacro %}

{% macro shared_columns(tag) %}
    ADD LR4 LR2 {{ cr.x_rows }} ; SET LR15 LR12 ;;
    SET LR8 {{ cr.edge_ds }} ; ADD LR6 LR4 CR1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR13 ;;
    DEC LR8 2 ;;
{% if common > 1 %}
prepare_{{ tag }}:
    MULT.RC.VE LR13 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR13 ; ADD LR4 LR4 {{ cr.in0_d3 }} ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.edge_tap }} LR15 ; ADD LR6 LR6 {{ cr.in0_d3 }} ; INC LR15 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR13 ; BLT.S LR15 LR8 prepare_{{ tag }} ;;
{% endif %}
    MULT.RC.VE LR13 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR13 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.edge_tap }} LR15 ; INC LR15 1 ;;
    SET LR3 LR2 ; SET LR5 CR0 ; SET LR4 LR2 ;;
shared_output_{{ tag }}:
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR6 CR0 ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ;;
    {{ shared_bank(tag ~ '_sum_', [common], cr.edge_tap, 'CR1') }}
    SET LR15 {{ cr.edge_ds }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.edge_tap }} LR15 ;;
    LD.MULT.CYCLIC LR15 {{ cr.edge_tap }} LR13 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ; INC LR15 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.edge_tap }} LR15 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    BEQ LR2 CR0 skip_left_{{ tag }} ; SET LR6 LR2 ;;
    DEC LR6 1 ;;
    {{ shared_bank(tag ~ '_a_', whole_sizes) }}
    B after_left_{{ tag }} ;;
skip_left_{{ tag }}:
    INC LR5 {{ whole_sizes|length }} ;;
after_left_{{ tag }}:
    SET LR6 LR2 ;;
    {{ shared_bank(tag ~ '_lb_', rest_sizes) }}
    ADD LR6 LR2 CR1 ;;
    {{ shared_bank(tag ~ '_c_', mixed_sizes) }}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR15 {{ cr.edge_tap }} LR13 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ; DEC LR15 1 ; LD.MULT.CYCLIC LR15 {{ cr.edge_tap }} LR13 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ; SET LR6 LR2 ;;
    {{ shared_bank(tag ~ '_b_', mixed_sizes) }}
    ADD LR6 LR2 CR1 ;;
    {{ shared_bank(tag ~ '_rc_', rest_sizes) }}
    SET LR6 LR2 ;;
    INC LR6 2 ;;
    BGE.S LR6 {{ cr.out0_d3 }} skip_right_{{ tag }} ;;
    {{ shared_bank(tag ~ '_d_', whole_sizes) }}
    B after_right_{{ tag }} ;;
skip_right_{{ tag }}:
    INC LR5 {{ whole_sizes|length }} ;;
after_right_{{ tag }}:
    INC LR3 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    ADD LR3 LR3 {{ cr.out0_d3 }} ;;
    DEC LR3 1 ; BLT.S LR5 {{ cr.weight_rows }} shared_output_{{ tag }} ;;
{% endmacro %}

    INC LR1 127 ; SET LR5 {{ cr.weight_rows }} ;;
    {{ column('direct_left', [0, 1]) }}
    INC LR2 1 ;;
    SET LR3 LR2 ; SET LR5 {{ cr.weight_rows }} ;;
{% if in0_d3 == 2 %}
    {{ column('direct_next', [-1, 0]) }}
{% else %}
    {{ column('direct_next', [-1, 0, 1]) }}
    INC LR2 1 ;;
shared_pair:
    {{ shared_columns('pair') }}
    INC LR2 2 ;;
    BLT.S LR2 {{ cr.out0_d3 }} shared_pair ;;
{% endif %}
    HALT ;;
{% elif pipelined %}
    INC LR1 127 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    {{ column('left', [0, 1]) }}
    INC LR2 1 ;;
    ADD LR4 LR2 CR1 ;;
    BGE.S LR4 {{ cr.out0_d3 }} right_column ;;
middle_column:
    SET LR3 LR2 ; SET LR5 CR0 ;;
    {{ column('middle', [-1, 0, 1]) }}
    INC LR2 1 ;;
    ADD LR4 LR2 CR1 ;;
    BLT.S LR4 {{ cr.out0_d3 }} middle_column ;;
right_column:
    SET LR3 LR2 ; SET LR5 CR0 ;;
    {{ column('right', [-1, 0]) }}
    HALT ;;
{% else %}
tile:
    SET LR3 LR2 ; SET LR5 CR0 ;;
output_channel:
{% if bias %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR13 ;;
{% endif %}
    MULT.RC.VE LR13 {{ 'CR1' if bias else 'CR0' }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR4 LR2 ; SET LR1 LR2 ; INC LR5 1 ;;
    DEC LR4 1 ; INC LR1 2 ;;
x_tap:
    BLT.S LR4 CR0 skip_x ;;
    BGE.S LR4 {{ cr.in0_d3 }} skip_x ;;
    SET LR6 LR4 ;;
{% if panels <= 8 %}
{% for p in range(panels) %}
    {{ panel(42, 'full_' ~ p) }}
{% endfor %}
{% else %}
    SET LR14 CR0 ;;
    INC LR14 {{ panels }} ;;
full_panel:
    {{ panel(42, 'full') }}
    DEC LR14 1 ;;
    BLT.S CR0 LR14 full_panel ;;
{% endif %}
{% if tail %}
    {{ panel(tail, 'tail') }}
{% endif %}
next_x:
    INC LR4 1 ;;
    BLT.S LR4 LR1 x_tap ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    ADD LR3 LR3 {{ cr.out0_d3 }} ; BLT.S LR5 {{ cr.weight_rows }} output_channel ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.out0_d3 }} tile ;;
    HALT ;;
skip_x:
    ADD LR5 LR5 {{ cr.x_rows }} ; B next_x ;;
{% endif %}
