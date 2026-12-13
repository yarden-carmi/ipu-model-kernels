{# The frozen chain takes topk VALUES, not indices. Let v be any such
   value, q=floor(v/224), r=v%224. The normalized grid point is
   (2*r-8, q-4.5). For either y tap to be in bounds at H=28, q must
   be 4 or 5. For either x tap to be in bounds at W=28, r must be
   within 0.5 + 1/27 of 4. Only values near 900 or 1124 can contribute.
   Even the finest floating NX8 mantissa has spacing >=8 there, with
   neither interval containing a lattice point. Sorting cannot change
   this. These bounds describe the frozen coordinate transform, not
   the output traversal. The merged score input needs no load;
   the channel-lane image input needs no gather or transpose.
   Keep the zero accumulator and write each channel plane's spatial
   tiles, masking the final tile of each plane. #}
{% macro store(mask) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR0 1
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; DEC LR0 1 ;;
plane:
    SET LR2 CR0 ; BLT.S {{ cr.last_full }} CR0 tail_row ;;
full_row:
    {{ store(cr.full) }} ; INC LR2 1 ; BLT.S LR2 {{ cr.last_full }} full_row ;;
tail_row:
    {{ store(cr.tail) }} ; INC LR1 1 ; BLT.S LR1 {{ cr.last_plane }} plane ;;
    HALT ;;
