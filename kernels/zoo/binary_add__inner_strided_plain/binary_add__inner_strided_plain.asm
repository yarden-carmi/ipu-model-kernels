{% set plane = out0_d0 * out0_d1 %}
{% set stride = plane % in0_d2 %}
{% set width = (in0_d2 + 127) // 128 %}
{% set group = 128 if in0_d2 % 128 == 0 and stride % 128 == 0 else
                64 if in0_d2 % 64 == 0 and stride % 64 == 0 else
                32 if in0_d2 % 32 == 0 and stride % 32 == 0 else
                16 if in0_d2 % 16 == 0 and stride % 16 == 0 else
                 8 if in0_d2 % 8 == 0 and stride % 8 == 0 else 1 %}
{% set phases = in0_d2 // group %}
{% set periodic = phases <= 32 and plane <= 32767 %}
{% set padded = out0_d2 <= 144 %}
{% set split = periodic and padded and out0_d2 > 128 %}
{% macro advance(reg, delta) %}
{% if delta > 0 %} INC {{ reg }} {{ delta }} ;
{% elif delta < 0 %} DEC {{ reg }} {{ -delta }} ;
{% endif %}
{% endmacro %}
{% set tile = 128 < out0_d2 <= 144 and out0_d2 % 16 == 0 and in1_d1 % 32 == 0 and in1_d1 <= 4096 and out0_d0 == 4 %}
{% if tile %}
{% set w = (in1_d0 * in1_d1 + 127) // 128 %}
{% set panels = out0_d2 // 16 %}
// Stage the main and residual RHS tiles separately to preserve cancellation.
{% macro unpack(start, count) %}
    SET LR3 CR0 ; SET LR6 CR9 ; SET LR7 CR13 ;;
    SET LR10 CR9 ; SET LR11 CR13 ; {% if start %}INC LR3 {{ start }} ;{% endif %} LD.MULT R0 LR3 CR10 ;;
    {% for p in range(count) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L CR15.H ; ACC.RESHAPE LRD6 LRD10 0 ; {% if p %}ADDBI LRD6 -8 ; ADDBI LRD10 8 ;{% else %}ADDB LRD6 LR9 ;{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L CR15.H ; ACC.RESHAPE LRD6 LRD10 0 ; ADDBI LRD6 8 ; ADDBI LRD10 8 ; {% if not loop.last %}INC LR3 1 ; LD.MULT R0 LR3 CR10 ;{% endif %} ;;
    {% endfor %}
{% endmacro %}
{% macro gather_lhs(seg, count) %}
    SET LR6 LR4 ; SET LR7 LR5 ; SET LR2 LR0 ;;
    DEC LR2 1 ;;
    {% if seg %}
    {% set off = 128 * plane %}
    {% for i in range((off // in0_d2 * width + 254) // 255) %}
    INC LR6 {{ [255, off // in0_d2 * width - i * 255] | min }} ;;
    {% endfor %}
    {{ advance('LR7', off % in0_d2) }} ;;
    SET LR3 CR0 ;;
    INC LR3 {{ in0_d2 }} ;;
    BLT.S LR7 LR3 select_{{ seg }} ;;
    SUB LR7 LR7 LR3 ; INC LR6 {{ width }} ;;
    {% endif %}
select_{{ seg }}:
    SET LR10 CR0 ; SET LR11 CR0 ;;
    {% set midpoint = phases // 2 %}
    INC LR11 {{ count - 3 }} ; INC LR10 {{ midpoint * group }} ;;
    BGE.S LR7 LR10 select_upper_{{ seg }} ; SET LR10 CR0 ;;
    INC LR10 {{ group }} ;;
    {% for p in range(phases) %}
    {% if p == midpoint %}
select_upper_{{ seg }}:
    INC LR10 {{ (p + 1) * group }} ;;
    {% endif %}
    {% if not loop.last and p != midpoint - 1 %}
    BLT.S LR7 LR10 prime_{{ seg }}_{{ p }} ; INC LR10 {{ group }} ;;
    {% else %}
    B prime_{{ seg }}_{{ p }} ;;
    {% endif %}
    {% endfor %}
    {% for p in range(phases) %}
    {% set col = p * group %}
    {% set prev = (col - stride) % in0_d2 %}
    {% set next = (col + stride) % in0_d2 %}
    {% set dr = ((plane + col) // in0_d2) * width + next // 128 - col // 128 %}
prime_{{ seg }}_{{ p }}:
    {% if col >= 128 %}INC LR6 1 ;{% endif %} {{ advance('LR7', prev % 128 - col) }} LD.MULT R0 LR6 {{ cr.in0 }} ;;
loop_{{ seg }}_{{ p }}:
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 CR12.H ; INC LR2 1 ; {{ advance('LR6', dr) }} {{ advance('LR7', col % 128 - prev % 128) }} LD.MULT R0 LR6 {{ cr.in0 }} ; BLT.S LR2 LR11 loop_{{ seg }}_{{ next // group }} ;;
    {{ advance('LR7', next % 128 - col % 128) }} B finish_{{ seg }} ;;
    {% endfor %}
finish_{{ seg }}:
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 CR12.H ; INC LR2 1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ 'CR12.L' if seg else 'CR15.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    DEC LR1 1 ;;
t_batch:
    SET LR4 CR0 ; SET LR5 LR14 ; SET LR15 CR0 ;;
    {% for i in range((out0_d1 + 254) // 255) %}
    INC LR15 {{ [255, out0_d1 - i * 255] | min }} ;;
    {% endfor %}
    SET LR8 LR14 ; SET LR12 CR0 ;;
t_group:
    SET LR3 LR12 ; SET LR13 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR14 ; SET LR11 CR14 ;;
    ADDBI LRD10 64 ;;
    SET LR2 LR11 ;;
t_panel:
    // Packed RHS lanes are indexed by a + 4*b. Keep eight b values
    // for this a in each tile, with sixteen consecutive c values each.
    SET LR6 CR8 ; SET LR7 CR11 ; SET LR10 CR14 ;;
    SET LR11 LR2 ; ADDB LRD6 LR8 ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
    {% for c in range(16) %}
    MULT.VE LR9 CR1 0 LR9 CR15.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD6 LRD10 0 ; {% if c %}ADDBI LRD10 1 ;{% endif %}
    INC LR3 {{ w }} ; {% if not loop.last %}LD.MULT R0 LR3 {{ cr.in1 }} ;{% else %}ACTIVATE.QUANTIZE identity CR15.L CR15.H CR10 LR13 ;{% endif %} ;;
    {% endfor %}
    SET LR10 LR13 ; SET LR11 CR0 ; LD.MULT R0 LR13 CR10 ;;
    INC LR11 {{ panels - 1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L CR15.H ; ACC.SUB ; ACTIVATE.QUANTIZE identity CR15.L CR15.H CR10 LR10 ; INC LR10 {{ panels }} ; INC LR13 1 ; BLT.S LR13 LR11 t_panel ;;
t_row:
    SET LR3 CR0 ;;
    INC LR3 {{ in0_d2 }} ;;
    BLT.S LR5 LR3 t_unpack ;;
    SUB LR5 LR5 LR3 ; INC LR4 {{ width }} ;;
t_unpack:
    {{ unpack(panels, 8) }}
    INC LR3 {{ panels - 7 }} ; ACTIVATE.QUANTIZE identity CR15.L CR15.H CR10 LR3 ;;
    {{ unpack(0, 8) }}
    INC LR3 {{ 2 * panels - 7 }} ; LD.MULT R0 LR3 CR10 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L CR15.H ; ACC.ADD ;;
    {{ gather_lhs(0, 128) }}
    // Each tail is already contiguous in its tile. Rotate its 16 lanes
    // into position rather than unpacking and spilling a second time.
    SET LR3 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR3 {{ panels - 1 }} ; LD.MULT.CYCLIC LR3 CR10 LR0 ; INC LR6 {{ 2 * panels - 1 }} ; INC LR7 128 ;;
    MULT.RC.VE LR9 CR1 0 LR0 CR15.L CR15.H ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 CR10 LR7 ; ADD LR10 LR9 LR7 ;;
    MULT.RC.VE LR10 CR1 0 LR0 CR15.L CR15.H ; ACC.ADD ;;
    {{ gather_lhs(1, out0_d2 - 128) }}
    INC LR9 16 ; INC LR5 4 ; DEC LR15 1 ; BEQ LR15 CR1 t_end ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
    BLT.S LR9 LR13 t_row ; INC LR8 4 ;;
    BLT.S LR8 LR13 t_group ;;
    SET LR8 LR14 ; INC LR12 1 ; B t_group ;;
t_end:
    INC LR14 1 ; INC LR15 4 ;;
    BLT.S LR14 LR15 t_batch ;;
    HALT ;;
{% else %}
{% macro store(mask) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR2 LR0 ;;
{% endmacro %}
{% macro sum_rhs() %}
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ;
{% endmacro %}
{% macro phase_cycle(p, prefix, finish) %}
    {% set col = p * group %}
    {% set next = (col + stride) % in0_d2 %}
    {% set dr = ((plane + col) // in0_d2) * width + next // 128 - col // 128 %}
{{ prefix }}_{{ p }}:
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; LD.MULT R1 LR3 {{ cr.in1 }} ; {{ advance('LR6', dr) }} {{ advance('LR7', next % 128 - col % 128) }} INC LR2 1 ; BEQ LR2 {{ cr.column_step ~ ('.H' if prefix == 'short' else '.L') if split else 'LR10' }} {{ finish }} ;;
    {{ sum_rhs() }} ADD LR3 LR3 {{ cr.in1_step }} ; SET LR11 LR7 ; LD.MULT R0 LR6 {{ cr.in0 }} ; B {{ prefix }}_{{ next // group }} ;;
{% endmacro %}

// LR4:LR5 is the physical origin of the strided input view. Each
// logical column advances its unpadded address by the view plane size.
// The RHS has b on lanes; c advances by the number of b blocks.
    DEC LR0 1 ; DEC LR2 1 ; DEC LR1 {{ 2 if split else 1 }} ;;
{% if split %}
    // Separate even/odd store pointers skip the setup word between segments.
    // Each pointer advances by two in its store word, before the address is read.
    DEC LR9 1 ; INC LR10 {{ group }} ;;
{% endif %}
{% if split and phases > 4 %}
    INC LR13 {{ (phases // 2) * group }} ;;
{% else %}
    INC LR13 127 ;;
{% endif %}
batch:
    SET LR4 CR0 ; SET LR5 LR14 ; SET LR15 {{ cr.dims }}.H ;;
    SET LR8 LR14 ; SET LR12 CR0 ;;
    DEC LR8 128 ;;
origin:
    {% if split %}SET LR11 LR10 ;{% endif %} BLT.S LR5 {{ cr.span }}.L row ;;
    SUB LR5 LR5 {{ cr.span }}.L ; INC LR4 {{ width }} ; B origin ;;
row:
    SET LR6 LR4 ; SET LR7 LR5 ; SET LR3 LR12 ;;
{% if padded and not split %}
    SET LR10 LR0 ; SET LR11 CR0 ;;
    INC LR10 {{ [out0_d2, 128] | min - 1 }} ;;
{% elif not split %}
    SET LR9 {{ cr.column_step }}.L ;;
segment:
    ADD LR10 LR2 LR9 ;;
    BLT.S LR10 LR13 segment_sized ;;
    SET LR10 LR13 ;;
segment_sized:
    ADD LR9 LR9 LR2 ;;
    SUB LR9 LR9 LR10 ; DEC LR10 1 ; SET LR11 CR0 ;;
{% endif %}

dispatch:
{% if periodic %}
    // Dispatch once per segment. Between successive columns only the
    // source row and lane deltas depend on the phase, not on the lane
    // remainder inside that phase.
{% if phases > 1 and not split %}
    INC LR11 {{ group }} ;;
{% endif %}
{% if split and phases > 4 %}
    BGE.S LR7 LR13 dispatch_upper ;;
{% endif %}
{% for p in range(phases) %}
    {% if split and phases > 4 and p == phases // 2 %}
dispatch_upper:
        INC LR11 {{ p * group }} ;;
    {% endif %}
    {% if not loop.last and not (split and phases > 4 and p == phases // 2 - 1) %}
    BLT.S LR7 LR11 enter_{{ p }} ; INC LR11 {{ group }} ;;
    {% else %}
    B enter_{{ p }} ;;
    {% endif %}
{% endfor %}
{% for p in range(phases) %}
    {% set col = p * group %}
    {% set next = (col + stride) % in0_d2 %}
enter_{{ p }}:
    {% if col >= 128 %}
    INC LR6 1 ; DEC LR7 128 ;;
    {% endif %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR11 LR7 ;;
    {% if split %}
    {{ phase_cycle(p, 'phase', 'full_' ~ (next // group)) }}
    {% else %}
    {{ phase_cycle(p, 'phase', 'exit_high' if next >= 128 else 'exit_segment') }}
    {% endif %}
{% endfor %}
{% if split %}
    // The full row leaves the source pointer in the next phase already.
    // Carry it straight into the short row, including a prefetch. The
    // destination counter continues through lane 127 and wraps modulo 128.
    {% for p in range(phases) %}
full_{{ p }}:
    {{ sum_rhs() }} ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR11 LR7 ; INC LR1 2 ; ADD LR3 LR3 {{ cr.in1_step }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {{ phase_cycle(p, 'short', 'exit_segment') }}
    {% endfor %}
{% else %}
{% if in0_d2 > 128 %}
exit_high:
    DEC LR6 1 ; INC LR7 128 ;;
{% endif %}
{% endif %}
exit_segment:
    {% if split %}
     {{ sum_rhs() }} ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 2 ; ADD LR5 LR5 {{ cr.dims }}.L ;;
    {% else %}
     {{ sum_rhs() }} ADD LR3 LR3 {{ cr.in1_step }} ;;
    {% endif %}
{% else %}
gather:
    BLT.S LR7 {{ cr.span }}.L locate ;;
    SUB LR7 LR7 {{ cr.span }}.L ; INC LR6 {{ width }} ; B gather ;;
locate:
    SET LR11 LR6 ;;
    BLT.S LR13 LR7 load_high ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR11 LR7 ; B load ;;
load_high:
    INC LR11 1 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    SET LR11 LR7 ;;
    DEC LR11 128 ;;
load:
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; LD.MULT R1 LR3 {{ cr.in1 }} ; INC LR2 1 ;;
    {{ sum_rhs() }} ADD LR3 LR3 {{ cr.in1_step }} ; ADD LR6 LR6 {{ cr.column_step }}.H ; {{ advance('LR7', stride) }} ;;
    BGE.S LR10 LR2 gather ;;
{% endif %}
{% if padded %}
    {% if out0_d2 > 128 and not split %}
    BNE LR2 LR13 tail_store ;;
    {{ store('CR15.L') }}
    SET LR10 LR0 ; SET LR11 CR0 ;;
    INC LR10 {{ out0_d2 - 129 }} ; B dispatch ;;
tail_store:
    {% endif %}
{% if split %}
    {# The last RHS add already wrote the tail. #}
{% elif out0_d2 != 128 %}
    {{ store(cr.tail ~ '.L') }}
    {% else %}
    {{ store('CR15.L') }}
    {% endif %}
{% else %}
    BNE LR2 LR13 segment_done ;;
    {{ store('CR15.L') }}
segment_done:
    BNE LR9 CR0 segment ;;
{% endif %}
    BEQ LR15 CR1 end_batch ; DEC LR15 1 ; {% if split %}SET LR2 LR0 ;{% else %}ADD LR5 LR5 {{ cr.dims }}.L ;{% endif %} INC LR8 {{ in1_d0 }} ;;
{% if in1_d0 * in1_d1 > 128 %}
    // LR8 runs from -128 to -1 (R1 modulo 256).
    BLT.S LR8 CR0 origin ;;
    DEC LR8 128 ; INC LR12 1 ; B origin ;;
{% else %}
    B origin ;;
{% endif %}
end_batch:
{% if out0_d2 > 144 and (out0_d1 * out0_d2) % 128 != 0 %}
    {{ store(cr.tail ~ '.L') }}
{% endif %}
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.dims }}.L batch ;;
    HALT ;;
{% endif %}
