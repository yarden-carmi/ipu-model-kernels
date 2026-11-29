{% set act = 'generic' if act_out0 == 'silu' else act_out0 %}
{% set full_copy = n // 128 %}
{% set groups = in0_d0 %}
{% set pack = [in0_d1, 128 // groups] | min %}
{% set chunks = (in0_d1 + pack - 1) // pack %}
{% set dx = m // in0_d2 %}
{% set dy = m % in0_d2 %}
{% set blocks = (out0_d1 + 127) // 128 - full_copy %}
{% set fast = groups == 4 and dy > 0 and dy <= 255 and dx % pack * groups >= groups - 1 and dx % pack * groups - (groups - 1) <= 255 %}
# For a three-tap period, each phase stays at one inner coordinate.
# Reload the input only when the scalar lane crosses a packed chunk.
{% set reuse = groups == 4 and n % 128 == 0 and 0 < dy <= 255 and 3 * dy % in0_d2 == 0 and 3 * m // in0_d2 < pack and k // groups >= 3 %}
{% set stride = 3 * m // in0_d2 * groups %}
{% set compact = reuse and 24 <= k // groups <= 48 and (k // groups) % 24 == 0 %}
{% set fused = compact and blocks == 1 and full_copy == 1 and bias %}
{% set combined = compact and 2 * dy < in0_d2 and 2 * dy <= 255 and 2 * dx * groups <= 255 %}

{% macro store(fn) %}
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{%- endmacro %}
{% macro finish(last) %}
{% if last and blocks == 1 %} ; ACTIVATE.QUANTIZE {{ act }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR3 1 ; INC LR14 1{% endif %}
{%- endmacro %}
{% macro copy_add(acc) %}
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; {{ acc }} ; INC LR2 1 ;;
{% endmacro %}
{% macro bias_add(acc) %}
    LD.MULT R0 LR7 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; {{ acc }} ; INC LR7 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR11 CR0 ; SET LR14 CR0 ;;
    INC LR11 128 ;;
{% for segment in range(5) %}
    LD.LUT {{ segment }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
{% if reuse %}
    SET LR10 CR0 ; SET LR12 CR0 ;;
    INC LR12 {{ pack * groups - stride + 3 }}{% if compact %} ; SET LR10 CR0{% endif %} ;;
{% if compact %}
# Stream single or split coefficients without a runtime precision test.
# Branches see the pre-word lane, so an unsplit final slab uses a bound
# one lower than the residual MAC, which doesn't increment that lane.
    INC LR10 {{ pack * groups - stride + 2 }} ;;
{% endif %}
{% endif %}
{% if fused %}
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
{% endif %}
pixel:
{% if full_copy == 1 %}
{% if not fused %}
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR2 1{% if fused %} ; SET LR7 CR0 ; LD.MULT R0 LR7 {{ cr.b }}{% endif %} ;;
{% if blocks != 1 or n % 128 %}
    INC LR1 1 ;;
{% endif %}
{% elif full_copy %}
    SET LR13 CR0 ;;
    INC LR13 {{ full_copy }} ;;
copy_block:
    {{ copy_add('ACC.ADD.FIRST') }}
    {{ store('identity') }}
    INC LR1 1 ; DEC LR13 1 ; BNE LR13 CR1 copy_block ;;
{% endif %}
{% if blocks == 1 and n % 128 == 0 %}
    SET LR6 CR0 ; SET LR7 CR0{% if full_copy == 1 %} ; INC LR1 1{% endif %} ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
{% else %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR13 CR0 ;;
    INC LR13 {{ blocks }} ; DEC LR6 1 ;;
gemm_block:
{% endif %}
{% if reuse %}
{% if blocks == 1 and n % 128 == 0 %}
{% if not fused %}
    SET LR8 LR4 ; SET LR9 LR5{% if bias %} ; LD.MULT R0 LR7 {{ cr.b }}{% endif %} ;;
{% endif %}
{% else %}
    SET LR8 LR4 ; SET LR9 LR5 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
{% endif %}
{% else %}
{% if blocks == 1 and n % 128 == 0 %}
    SET LR8 LR4 ; SET LR9 LR5 ; SET LR15 LR14 ;;
    SET LR10 CR0 ; SET LR12 CR0 ;;
    INC LR10 {{ k // groups }} ; INC LR12 {{ pack * groups }} ;;
{% else %}
    SET LR8 LR4 ; SET LR9 LR5 ; SET LR15 LR14 ;;
    SET LR10 CR0 ; SET LR12 CR0 ;;
    INC LR10 {{ k // groups }} ; INC LR12 {{ pack * groups }} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
{% endif %}
{% endif %}
{% if bias %}
{% if reuse and blocks == 1 and n % 128 == 0 %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR7 1{% if fused %} ; SET LR8 LR4 ; SET LR9 LR5{% endif %} ; LD.MULT R0 LR7 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
{% else %}
    {{ bias_add('ACC.ADD.FIRST') }}
    {{ bias_add('ACC.ADD') }}
{% endif %}
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}

# LR8 is the packed row, LR9 the lane of the first slab and LR15 the
# inner coordinate of the flat view index within a slab. Taps at equal
# indices in different slabs share the row and occupy consecutive lanes.
{% macro product(slot) %}
MULT.RC.VE {{ slot }} LR9 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD
{%- endmacro %}
{% macro phase(p) %}
{% if p %}
    SET LR8 LR4 ; SET LR9 LR5 ; SET LR15 LR14 ;;
{% endif %}
{% if p == 2 and combined %}
    # Test the original inner coordinate against the precomputed wrap threshold.
    ADD LR8 LR8 {{ cr.full }}.H ; INC LR9 {{ 2 * dx * groups }} ; BLT.S LR14 {{ cr.copy_tail }}.H phase_y_2_combined ;;
    SUB LR8 LR8 {{ cr.row_period }}.H ; INC LR9 {{ groups }} ;;
phase_y_2_combined:
{% elif p == 1 and compact %}
    ADD LR8 LR8 {{ cr.pixel_step }}.H ; INC LR9 {{ dx * groups }} ; BLT.S LR14 {{ cr.copy_tail }}.L phase_y_1_compact ;;
    SUB LR8 LR8 {{ cr.row_period }}.H ; INC LR9 {{ groups }} ;;
phase_y_1_compact:
{% else %}
{% for j in range(p) %}
    ADD LR8 LR8 {{ cr.pixel_step }}.H ; INC LR15 {{ dy }} ;{% if dx %} INC LR9 {{ dx * groups }} ;{% endif %} ;;
    BLT.S LR15 {{ cr.row_period }}.L phase_y_{{ p }}_{{ j }} ;;
    SUB LR15 LR15 {{ cr.row_period }}.L ; SUB LR8 LR8 {{ cr.row_period }}.H ; INC LR9 {{ groups }} ;;
phase_y_{{ p }}_{{ j }}:
{% endfor %}
{% endif %}
{% if compact %}
{% if p or not bias or blocks != 1 %}
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
{% endif %}
{% for j in range(k // groups // 3) %}
{% set more = not loop.last %}
{% for g in range(4) %}
{% set split = g == 1 or g == 3 and p == 2 and (j % 8 == 5 or j == 7) %}
{% set last = loop.last and j == k // groups // 3 - 1 and p == 2 %}
    {{ product('LR0') }}{% if g %} ; INC LR9 1{% elif j %} ; INC LR9 {{ stride - 3 }}{% endif %}{% if split or not last %} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} {{ 'LR11' if split else 'LR0' }}{% endif %}{% if more and loop.last and not split %} ; BLT.S LR9 LR10 phase_keep_{{ p }}_{{ j }}{% endif %}{{ finish(last and not split) }} ;;
{% if split %}
    {{ product('LR11') }}{% if not last %} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0{% endif %}{% if more and loop.last %} ; BLT.S LR9 LR12 phase_keep_{{ p }}_{{ j }}{% endif %}{{ finish(last) }} ;;
{% endif %}
{% endfor %}
{% if not loop.last %}
    DEC LR9 {{ pack * groups }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
phase_keep_{{ p }}_{{ j }}:
{% endif %}
{% endfor %}
{% else %}
    DEC LR9 {{ stride - 3 }} ; INC LR10 {{ (k // groups + 2 - p) // 3 }} ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
phase_tap_{{ p }}:
    {{ product('LR0') }} ; INC LR9 {{ stride - 3 }} ; DEC LR10 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
    {{ product('LR0') }} ; INC LR9 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR11 ;;
    {{ product('LR11') }} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
    {{ product('LR0') }} ; INC LR9 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
    {{ product('LR0') }} ; INC LR9 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR11 ; BEQ LR10 CR0 phase_end_{{ p }} ;;
    {{ product('LR11') }} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; BLT.S LR9 LR12 phase_tap_{{ p }} ;;
    DEC LR9 {{ pack * groups }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ; BEQ LR0 CR0 phase_tap_{{ p }} ;;
phase_end_{{ p }}:
    {{ product('LR11') }}{% if p < 2 %} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0{% endif %} ;;
{% endif %}
{% endmacro %}
{% if reuse %}
{% for p in range(3) %}
    {{ phase(p) }}
{% endfor %}
{% else %}
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
tap:
{% for g in range(groups) %}
# Full-width blocks use one weight row for slabs 0 and 2, two for 1 and 3.
{% if groups == 4 and n % 128 == 0 and loop.index in [1, 3] %}
    {{ product('LR0') }} ; INC LR6 1 ; {% if loop.first %}DEC LR10 1{% else %}INC LR9 1{% if fast %} ; ADD LR8 LR8 {{ cr.pixel_step }}.H{% endif %}{% endif %} ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
{% else %}
    {{ product('LR0') }} ; INC LR6 1{% if loop.first %} ; DEC LR10 1{% else %} ; INC LR9 1{% endif %} ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR11{% if fast and loop.last %} ; BEQ LR10 CR0 last_product{% endif %} ;;
{% if fast and loop.last %}
    # Stream the next weight in the last MAC word of each nonterminal group.
    # MULT sees the updated LR, so advance its scalar lane after this word.
    {{ product('LR11') }} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; BLT.S LR15 {{ cr.row_period }}.L tap_lane ;;
{% else %}
    {{ product('LR11') }}{% if not loop.last %} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0{% else %} ; BEQ LR10 CR0 taps_done{% endif %}{% if fast and loop.index == 1 and n % 128 != 0 %} ; INC LR15 {{ dy }}{% endif %}{% if fast and loop.index == 2 %}{% if n % 128 == 0 %} ; INC LR15 {{ dy }}{% else %} ; ADD LR8 LR8 {{ cr.pixel_step }}.H{% endif %}{% endif %} ;;
{% endif %}
{% endif %}
{% endfor %}
{% if fast %}
    SUB LR15 LR15 {{ cr.row_period }}.L ; SUB LR8 LR8 {{ cr.row_period }}.H ; INC LR9 {{ dx % pack * groups + 1 }} ; LD.MULT R0 LR8 {{ cr.in0 }} ; BLT.S LR9 {{ cr.copy_tail }}.H tap ;;
    SUB LR9 LR9 LR12 ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ; BEQ LR0 CR0 tap ;;
tap_lane:
    INC LR9 {{ dx % pack * groups - (groups - 1) }} ; LD.MULT R0 LR8 {{ cr.in0 }} ; BLT.S LR9 {{ cr.full }}.H tap ;;
    SUB LR9 LR9 LR12 ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ; BEQ LR0 CR0 tap ;;
last_product:
    {{ product('LR11') }}{% if n % 128 %} ; SET LR12 CR0{% endif %} ;;
{% else %}
    INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
{% if groups > 1 and not fast %}
    DEC LR9 {{ groups - 1 }} ;;
{% endif %}
{% if dx // pack + dy * chunks and not fast %}
    ADD LR8 LR8 {{ cr.pixel_step }}.H ;;
{% endif %}
{% if dx % pack and not fast %}
    INC LR9 {{ (dx % pack) * groups }} ;;
{% endif %}
{% if dy %}
    {% for i in range(0 if fast else (dy + 254) // 255) %}
    INC LR15 {{ [255, dy - i * 255] | min }} ;;
    {% endfor %}
    BLT.S LR15 {{ cr.row_period }}.L tap_lane ;;
    SUB LR15 LR15 {{ cr.row_period }}.L ; SUB LR8 LR8 {{ cr.row_period }}.H ; INC LR9 {{ groups }} ;;
tap_lane:
{% endif %}
    LD.MULT R0 LR8 {{ cr.in0 }} ; BLT.S LR9 LR12 tap ;;
    SUB LR9 LR9 LR12 ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ; BEQ LR0 CR0 tap ;;
{% endif %}
{% endif %}

taps_done:
{% if n % 128 %}
{% if not fast %}
    SET LR12 CR0 ;;
{% endif %}
    INC LR12 {{ blocks }} ;;
    BNE LR13 LR12 direct ;;
    {{ store(act) }}
    {{ copy_add('ACC.ADD.FIRST') }}
    ACTIVATE.QUANTIZE identity {{ cr.copy_tail }}.L {{ cr.qf_in1 }}.L {{ cr.copy }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.copy }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR1 {{ cr.out0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
    {{ store('identity') }}
    BEQ LR0 CR0 block_done ;;
direct:
{% endif %}
{% if not compact or blocks != 1 %}
    {{ store(act) }}
{% endif %}
{% if n % 128 %}
block_done:
{% endif %}
{% if blocks != 1 or n % 128 %}
    INC LR1 1 ; DEC LR13 1 ; BNE LR13 CR1 gemm_block ;;
{% endif %}

{% if blocks == 1 and n % 128 == 0 %}
{% if compact %}
    INC LR1 1 ; INC LR4 {{ chunks }} ; BGE.S LR3 {{ cr.pixel_step }}.L done ;;
{% else %}
    INC LR1 1 ; INC LR3 1 ; INC LR14 1 ;;
    INC LR4 {{ chunks }} ; BGE.S LR3 {{ cr.pixel_step }}.L done ;;
{% endif %}
{% else %}
    INC LR3 1 ; INC LR14 1 ; INC LR4 {{ chunks }} ;;
    BGE.S LR3 {{ cr.pixel_step }}.L done ;;
{% endif %}
    {% if fused %}LD.MULT R0 LR2 {{ cr.in1 }} ; {% endif %}BLT.S LR14 {{ cr.row_period }}.L pixel ;;
    SET LR14 CR0 ; SUB LR4 LR4 {{ cr.row_period }}.H ; INC LR5 {{ groups }} ;;
{% if reuse %}
    SET LR15 CR0 ;;
    INC LR15 {{ pack * groups }} ;;
    BLT.S LR5 LR15 pixel ;;
{% else %}
    # LR12 can have been reused by the copy path.
    SET LR12 CR0 ;;
    INC LR12 {{ pack * groups }} ;;
    BLT.S LR5 LR12 pixel ;;
{% endif %}
    SET LR5 CR0 ; INC LR4 1 ; BEQ LR0 CR0 pixel ;;
done:
    HALT ;;
