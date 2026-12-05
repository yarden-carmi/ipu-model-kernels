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
    {{ sum_rhs() }} ADD LR3 LR3 {{ cr.in1_width }} ; SET LR11 LR7 ; LD.MULT R0 LR6 {{ cr.in0 }} ; B {{ prefix }}_{{ next // group }} ;;
{% endmacro %}

// LR4:LR5 is the physical origin of the strided input view. Each
// logical column advances its unpadded address by the view plane size.
// The packed input has (b,a) on lanes; its row pointer advances along c.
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
    SUB LR5 LR5 {{ cr.span }}.L ; ADD LR4 LR4 {{ cr.span }}.H ; B origin ;;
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
    {{ sum_rhs() }} ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR11 LR7 ; INC LR1 2 ; ADD LR3 LR3 {{ cr.in1_width }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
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
    {{ sum_rhs() }} ADD LR3 LR3 {{ cr.in1_width }} ;;
    {% endif %}
{% else %}
gather:
    BLT.S LR7 {{ cr.span }}.L locate ;;
    SUB LR7 LR7 {{ cr.span }}.L ; ADD LR6 LR6 {{ cr.span }}.H ; B gather ;;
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
    {{ sum_rhs() }} ADD LR3 LR3 {{ cr.in1_width }} ; ADD LR6 LR6 {{ cr.column_step }}.H ; {{ advance('LR7', stride) }} ;;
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
    BEQ LR15 CR1 end_batch ; DEC LR15 1 ; {% if split %}SET LR2 LR0 ;{% else %}ADD LR5 LR5 {{ cr.dims }}.L ;{% endif %} ADD LR8 LR8 {{ cr.dims }}.L ;;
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
