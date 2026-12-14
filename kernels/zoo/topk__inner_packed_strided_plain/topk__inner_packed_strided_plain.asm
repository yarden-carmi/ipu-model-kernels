{# The frozen chain takes topk VALUES, not indices. Its divisor 224 is
   a literal in the reference, not the stored score tensor's width.
   Let v be any selected value, q=floor(v/224), r=v%224. The grid point is
   (2*r-8, q-4.5). For either y tap to be in bounds at H=28, q must
   be 4 or 5. For either x tap to be in bounds at W=28, r must be
   within 0.5 + 1/27 of 4. Only values near 900 or 1124 can contribute.
   For e3 and the proposed e4 override, decoded scores in those
   quotient bins are multiples of 8 (or coarser), so r cannot be 4.
   The nearest possible rejected x coordinates are already at least
   8 in magnitude; rejected y coordinates are at least 1.5. The
   grid rounding in the recorded call does not move those into
   the sampler's support. Sorting cannot change the result. The
   bounds describe the frozen sampler, not the packed input size or the
   output traversal. The traversal handles both full and partial rows.
   Neither the merged scores nor the channel-lane image need a load.
   Keep the zero accumulator and write each channel plane's spatial
   tiles, masking the final tile of each plane. #}
{% macro store(mask) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR0 1
{% endmacro %}
    SET LR3 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    {# AAQ sees the increment in its own word, so seed the offset at -1. #}
    MULT.EE LR3 CR0 0 LR3 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; DEC LR0 1 ;;
plane:
    SET LR2 CR0 ; BLT.S {{ cr.last_full_index }} CR0 tail_row ;;
full_row:
    {{ store(cr.full) }} ; INC LR2 1 ; BLT.S LR2 {{ cr.last_full_index }} full_row ;;
tail_row:
    {{ store(cr.tail) }} ; INC LR1 1 ; BLT.S LR1 {{ cr.last_plane_index }} plane ;;
    HALT ;;
